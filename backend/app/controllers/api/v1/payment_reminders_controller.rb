# frozen_string_literal: true

module Api
  module V1
    class PaymentRemindersController < ApplicationController
      class ReminderError < StandardError; end

      before_action :authenticate_user!
      before_action :set_group

      def create
        @group.with_lock do
          raise ReminderError, 'Restore this group before sending reminders' if @group.archived?

          # Recheck membership after acquiring the lock in case the sender was removed while waiting.
          @group.group_memberships.find_by!(user: current_user)
          recipient = @group.members.find(reminder_params[:to_user_id])
          amount = payable_amount(recipient)
          raise ReminderError, 'This member has no outstanding payment to you' unless amount.positive?
          raise ReminderError, 'Guest members cannot receive payment reminders' if recipient.is_guest?
          raise ReminderError, 'This member has turned off payment reminders' unless recipient.notify_payment_reminder?

          next_available_at = next_reminder_at(recipient)
          if next_available_at && next_available_at > Time.current
            render_cooldown(next_available_at)
            return
          end

          @notification = recipient.notifications.create!(
            actor: current_user, group: @group, notifiable: @group,
            event_type: 'payment_reminder', title: "Payment reminder from #{current_user.name}",
            body: "#{current_user.name} reminded you to pay #{@group.currency} #{format('%.2f', amount)} " \
                  "in #{@group.name}.",
            url: "/groups/#{@group.id}"
          )
        end

        deliver_push
        render json: {
          message: 'Payment reminder sent',
          next_available_at: (@notification.created_at + Notification::PAYMENT_REMINDER_COOLDOWN).iso8601
        }, status: :created
      rescue ReminderError => e
        render json: { errors: [e.message] }, status: :unprocessable_entity
      end

      private

      def set_group
        @group = current_user.groups.find(params[:group_id])
      end

      def reminder_params
        params.require(:payment_reminder).permit(:to_user_id)
      end

      def payable_amount(recipient)
        row = Balances::SettlementPlanner.new(@group).call.find do |settlement|
          settlement[:from_user_id] == recipient.id && settlement[:to_user_id] == current_user.id
        end
        row ? row[:amount].to_d : 0.to_d
      end

      def next_reminder_at(recipient)
        last_sent_at = @group.notifications.payment_reminders
                             .where(actor: current_user, user: recipient).maximum(:created_at)
        last_sent_at && (last_sent_at + Notification::PAYMENT_REMINDER_COOLDOWN)
      end

      def render_cooldown(next_available_at)
        response.set_header('Retry-After', (next_available_at - Time.current).ceil.to_s)
        render json: { errors: ['A reminder was already sent. You can remind this member again after 24 hours'],
                       next_available_at: next_available_at.iso8601 }, status: :too_many_requests
      end

      def deliver_push
        PushNotifications::Sender.call(@notification)
      rescue StandardError => e
        Rails.logger.error("[PaymentReminders] Push failed for #{@notification.id}: #{e.class}: #{e.message}")
      end
    end
  end
end
