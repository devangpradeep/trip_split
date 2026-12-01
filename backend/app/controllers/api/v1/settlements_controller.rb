# frozen_string_literal: true

module Api
  module V1
    class SettlementsController < ApplicationController
      class SettlementValidationError < StandardError; end

      before_action :authenticate_user!
      before_action :set_group
      before_action :ensure_active_group!, only: :destroy
      before_action :set_settlement, only: %i[show destroy]
      before_action :ensure_can_delete_settlement!, only: %i[destroy]

      def index
        @settlements = @group.settlements.includes(:from_user, :to_user).order(date: :desc)
        render json: @settlements, include: {
          from_user: { only: %i[id name avatar_url is_guest] },
          to_user: { only: %i[id name avatar_url is_guest] }
        }
      end

      def create
        if settlement_params[:payment_attempt_id].present?
          record_payment_attempt
          return
        end

        from_user = resolve_from_user!
        to_user = find_settlement_recipient!(from_user)
        amount = settlement_amount!

        # Serialize the balance check and payment write for the whole group.
        @group.with_lock do
          raise SettlementValidationError, 'Restore this group before changing settlements' if @group.archived?

          if @group.settlement_attempts.pending.exists?(user: from_user)
            raise SettlementValidationError, 'Resolve your pending UPI payment before recording another settlement'
          end

          max_payable = max_payable_to(to_user.id, from_user.id)
          raise SettlementValidationError, 'No payable balance found for this member' if max_payable <= 0

          if amount > max_payable
            raise SettlementValidationError, "Amount exceeds payable limit of #{format('%.2f', max_payable.to_f)}"
          end

          @settlement = @group.settlements.build(
            from_user: from_user,
            to_user: to_user,
            amount: amount,
            date: settlement_params[:date].presence || Date.current,
            note: settlement_params[:note]
          )

          @settlement.save!
        end
        notify_settlement_created(@settlement) unless from_user.is_guest?

        render json: @settlement, status: :created, include: {
          from_user: { only: %i[id name avatar_url is_guest] },
          to_user: { only: %i[id name avatar_url is_guest] }
        }
      rescue SettlementValidationError => e
        render json: { errors: [e.message] }, status: :unprocessable_entity
      rescue ActiveRecord::RecordInvalid
        render json: { errors: @settlement.errors.full_messages }, status: :unprocessable_entity
      end

      def show
        render json: @settlement, include: {
          from_user: { only: %i[id name avatar_url is_guest] },
          to_user: { only: %i[id name avatar_url is_guest] }
        }
      end

      def destroy
        recipients = [@settlement.from_user, @settlement.to_user]
        amount = @settlement.amount

        @settlement.destroy
        notify_settlement_deleted(recipients, amount)

        head :no_content
      end

      private

      def set_group
        @group = current_user.groups.find(params[:group_id])
      end

      def ensure_active_group!
        return unless @group.archived?

        render json: { error: 'Restore this group before changing settlements' }, status: :unprocessable_entity
      end

      def set_settlement
        @settlement = @group.settlements.find(params[:id])
      end

      def settlement_params
        params.require(:settlement).permit(:to_user_id, :from_user_id, :amount, :date, :note, :payment_attempt_id)
      end

      def record_payment_attempt
        created = false
        @group.with_lock do
          attempt = @group.settlement_attempts.where(user: current_user).find(settlement_params[:payment_attempt_id])
          if attempt.recorded?
            if attempt.settlement.nil?
              render json: { errors: ['The recorded settlement was deleted. Refresh the group'] }, status: :conflict
              return
            end
            @settlement = attempt.settlement
          else
            raise SettlementValidationError, 'This payment attempt was cancelled' if attempt.cancelled?
            raise SettlementValidationError, 'Restore this group before changing settlements' if @group.archived?

            payable = max_payable_to(attempt.to_user_id, current_user.id)
            if attempt.amount > payable
              raise SettlementValidationError,
                    'Balance changed. Your payment is still pending recording. ' \
                    'Check the payment and contact the group owner; do not pay again'
            end

            @settlement = @group.settlements.create!(from_user: current_user, to_user: attempt.to_user,
                                                     amount: attempt.amount, date: attempt.date, note: attempt.note)
            attempt.update!(settlement: @settlement, status: :recorded)
            created = true
          end
        end

        notify_settlement_created(@settlement) if created
        render json: @settlement, status: created ? :created : :ok, include: {
          from_user: { only: %i[id name avatar_url is_guest] },
          to_user: { only: %i[id name avatar_url is_guest] }
        }
      end

      def resolve_from_user!
        from_id = settlement_params[:from_user_id]
        return current_user if from_id.blank?

        # Proxy settlement: current_user must be admin/owner, target must be a guest
        unless @group.created_by_id == current_user.id ||
               @group.group_memberships.exists?(user_id: current_user.id, role: 'admin')
          raise SettlementValidationError, 'Only admins can settle on behalf of others'
        end

        proxy = @group.members.find_by(id: from_id)
        raise SettlementValidationError, 'Member not found in group' unless proxy
        raise SettlementValidationError, 'Can only settle on behalf of guest members' unless proxy.is_guest?

        proxy
      end

      def find_settlement_recipient!(from_user)
        recipient_id = settlement_params[:to_user_id]
        raise SettlementValidationError, 'Recipient is required' if recipient_id.blank?

        recipient = @group.members.find_by(id: recipient_id)
        raise SettlementValidationError, 'Recipient must be a member of this group' unless recipient
        raise SettlementValidationError, 'Cannot settle with the same person' if recipient.id == from_user.id

        recipient
      end

      def settlement_amount!
        amount = BigDecimal(settlement_params[:amount].to_s)
        raise SettlementValidationError, 'Amount must be greater than zero' if amount <= 0

        amount.round(2)
      rescue ArgumentError
        raise SettlementValidationError, 'Invalid settlement amount'
      end

      def max_payable_to(recipient_id, from_user_id)
        settlement = Balances::SettlementPlanner.new(@group).call.find do |candidate|
          candidate[:from_user_id] == from_user_id && candidate[:to_user_id] == recipient_id
        end

        settlement&.fetch(:amount, 0) || 0
      end

      def ensure_can_delete_settlement!
        return if @settlement.from_user_id == current_user.id
        return if @group.group_memberships.exists?(user_id: current_user.id, role: 'admin')

        render json: { error: 'Only group admins or the member who recorded this settlement can delete it' },
               status: :forbidden
      end

      def notify_settlement_created(settlement)
        Notifications::Creator.call(
          recipients: [settlement.to_user],
          actor: current_user,
          group: @group,
          notifiable: settlement,
          event_type: 'settlement_created',
          title: "Settlement recorded in #{@group.name}",
          body: "#{current_user.name} recorded #{notification_amount(settlement.amount)}",
          url: "/groups/#{@group.id}"
        )
      end

      def notify_settlement_deleted(recipients, amount)
        Notifications::Creator.call(
          recipients: recipients,
          actor: current_user,
          group: @group,
          event_type: 'settlement_deleted',
          title: "Settlement deleted in #{@group.name}",
          body: "#{current_user.name} deleted a settlement for #{notification_amount(amount)}",
          url: "/groups/#{@group.id}"
        )
      end

      def notification_amount(amount)
        "#{@group.currency} #{format('%.2f', amount.to_d)}"
      end
    end
  end
end
