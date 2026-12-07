# frozen_string_literal: true

class Group < ApplicationRecord
  belongs_to :created_by, class_name: 'User'

  has_many :group_memberships, dependent: :destroy
  has_many :members, through: :group_memberships, source: :user
  has_many :group_invites, dependent: :destroy
  has_many :expenses, dependent: :destroy
  has_many :settlement_attempts, dependent: :destroy
  has_many :settlements, dependent: :destroy
  has_many :notifications, dependent: :nullify

  attribute :currency, :string, default: 'INR'

  validates :name, presence: true
  validates :currency, presence: true

  def archived?
    archived_at.present?
  end

  def active?
    !archived?
  end

  def member_removable?(user_id, by:)
    created_by_id == by.id && active? && user_id != by.id && !member_has_financial_history?(user_id)
  end

  def member_has_financial_history?(user_id)
    expenses.exists?(paid_by_id: user_id) ||
      ExpenseSplit.where(expense: expenses, user_id: user_id).exists? ||
      settlements.where('from_user_id = :user_id OR to_user_id = :user_id', user_id: user_id).exists?
  end
end
