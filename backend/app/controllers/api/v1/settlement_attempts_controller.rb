# frozen_string_literal: true

module Api
  module V1
    class SettlementAttemptsController < ApplicationController
      before_action :authenticate_user!
      before_action :set_group

      def index
        render json: attempts.pending.includes(:to_user).map { |attempt| attempt_json(attempt) }
      end

      def create
        @group.with_lock do
          existing = attempts.pending.first
          if existing
            render json: {
              errors: ['Resolve your pending payment before starting another one'],
              payment_attempt: attempt_json(existing)
            }, status: :conflict
            return
          end

          raise ArgumentError, 'Restore this group before starting a payment' if @group.archived?
          raise ArgumentError, 'UPI is only supported for INR groups' unless @group.currency == 'INR'

          recipient = @group.members.find(input[:to_user_id])
          raise ArgumentError, 'Recipient has no UPI ID' if recipient.upi_id.blank?

          amount = BigDecimal(input[:amount].to_s).round(2)
          raise ArgumentError, 'Amount must be greater than zero' unless amount.finite? && amount.positive?

          payable = Balances::SettlementPlanner.new(@group).call.find do |candidate|
            candidate[:from_user_id] == current_user.id && candidate[:to_user_id] == recipient.id
          end
          if payable.nil? || amount > payable[:amount]
            raise ArgumentError, 'Balance changed. Refresh the group before starting a payment'
          end

          attempt = attempts.create!(to_user: recipient, amount: amount,
                                     date: input[:date].presence || Date.current, note: input[:note])
          render json: attempt_json(attempt), status: :created
        end
      rescue ArgumentError => e
        render json: { errors: [e.message] }, status: :unprocessable_entity
      rescue ActiveRecord::RecordInvalid => e
        render json: { errors: e.record.errors.full_messages }, status: :unprocessable_entity
      end

      def destroy
        @group.with_lock do
          attempt = attempts.find(params[:id])
          if attempt.recorded?
            render json: { errors: ['This payment was already recorded. Refresh the group'] }, status: :conflict
            return
          end

          attempt.update!(status: :cancelled)
        end
        head :no_content
      end

      private

      def set_group
        @group = current_user.groups.find(params[:group_id])
      end

      def attempts
        @group.settlement_attempts.where(user: current_user)
      end

      def input
        params.require(:payment_attempt).permit(:to_user_id, :amount, :date, :note)
      end

      def attempt_json(attempt)
        attempt.as_json(only: %i[id amount date note status created_at],
                        include: { to_user: { only: %i[id name] } })
      end
    end
  end
end
