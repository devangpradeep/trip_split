# frozen_string_literal: true

class CreateSettlementAttempts < ActiveRecord::Migration[8.1]
  def change
    create_table :settlement_attempts, id: :uuid do |t|
      t.references :group, type: :uuid, null: false, foreign_key: true
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.references :to_user, type: :uuid, null: false, foreign_key: { to_table: :users }
      t.references :settlement, type: :uuid, foreign_key: { on_delete: :nullify }, index: { unique: true }
      t.decimal :amount, precision: 14, scale: 2, null: false
      t.date :date, null: false
      t.text :note
      t.string :status, null: false, default: 'pending'
      t.timestamps
    end

    add_index :settlement_attempts, %i[group_id user_id], unique: true,
              where: "status = 'pending'", name: 'index_pending_settlement_attempt_per_payer'
    add_check_constraint :settlement_attempts, 'amount > 0', name: 'settlement_attempt_positive_amount'
    add_check_constraint :settlement_attempts, "status IN ('pending', 'recorded', 'cancelled')",
                         name: 'settlement_attempt_status'
  end
end
