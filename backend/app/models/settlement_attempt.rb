# frozen_string_literal: true

class SettlementAttempt < ApplicationRecord
  belongs_to :group
  belongs_to :user
  belongs_to :to_user, class_name: 'User'
  belongs_to :settlement, optional: true

  enum :status, { pending: 'pending', recorded: 'recorded', cancelled: 'cancelled' }

  validates :amount, numericality: { greater_than: 0 }
  validates :date, presence: true
end
