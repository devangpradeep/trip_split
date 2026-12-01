# frozen_string_literal: true

class AddPaymentReminders < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :notify_payment_reminder, :boolean, null: false, default: true
    add_index :notifications, %i[group_id actor_id user_id created_at],
              where: "event_type = 'payment_reminder'", name: 'index_notifications_on_payment_reminder_cooldown'
  end
end
