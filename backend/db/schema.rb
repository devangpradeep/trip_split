# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_01_090000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pgcrypto"

  create_table "active_storage_attachments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "blob_id", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.uuid "record_id", null: false
    t.string "record_type", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.string "content_type"
    t.datetime "created_at", null: false
    t.string "filename", null: false
    t.string "key", null: false
    t.text "metadata"
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "expense_splits", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.decimal "amount"
    t.datetime "created_at", null: false
    t.uuid "expense_id", null: false
    t.datetime "updated_at", null: false
    t.uuid "user_id", null: false
    t.index ["expense_id"], name: "index_expense_splits_on_expense_id"
    t.index ["user_id"], name: "index_expense_splits_on_user_id"
  end

  create_table "expenses", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.decimal "amount"
    t.string "category"
    t.datetime "created_at", null: false
    t.uuid "created_by_id", null: false
    t.string "currency"
    t.date "date"
    t.string "description"
    t.uuid "group_id", null: false
    t.uuid "paid_by_id", null: false
    t.string "split_type"
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_expenses_on_created_by_id"
    t.index ["group_id"], name: "index_expenses_on_group_id"
    t.index ["paid_by_id"], name: "index_expenses_on_paid_by_id"
  end

  create_table "group_invites", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.datetime "created_at", null: false
    t.uuid "created_by_id", null: false
    t.datetime "expires_at"
    t.uuid "group_id", null: false
    t.datetime "revoked_at"
    t.string "token", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_group_invites_on_created_by_id"
    t.index ["group_id"], name: "index_group_invites_on_group_id"
    t.index ["revoked_at"], name: "index_group_invites_on_revoked_at"
    t.index ["token"], name: "index_group_invites_on_token", unique: true
  end

  create_table "group_memberships", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.datetime "created_at", null: false
    t.uuid "group_id", null: false
    t.string "role"
    t.datetime "updated_at", null: false
    t.uuid "user_id", null: false
    t.index ["group_id", "user_id"], name: "index_group_memberships_on_group_id_and_user_id", unique: true
    t.index ["group_id"], name: "index_group_memberships_on_group_id"
    t.index ["user_id"], name: "index_group_memberships_on_user_id"
  end

  create_table "groups", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.uuid "created_by_id", null: false
    t.string "currency"
    t.text "description"
    t.string "name"
    t.boolean "simplify_debts", default: false, null: false
    t.datetime "updated_at", null: false
    t.index ["archived_at"], name: "index_groups_on_archived_at"
    t.index ["created_by_id"], name: "index_groups_on_created_by_id"
  end

  create_table "jwt_denylists", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "exp"
    t.string "jti"
    t.datetime "updated_at", null: false
    t.index ["jti"], name: "index_jwt_denylists_on_jti"
  end

  create_table "notifications", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "actor_id"
    t.text "body"
    t.datetime "created_at", null: false
    t.string "event_type", null: false
    t.uuid "group_id"
    t.uuid "notifiable_id"
    t.string "notifiable_type"
    t.datetime "read_at"
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.string "url"
    t.uuid "user_id", null: false
    t.index ["actor_id"], name: "index_notifications_on_actor_id"
    t.index ["group_id", "actor_id", "user_id", "created_at"], name: "index_notifications_on_payment_reminder_cooldown", where: "((event_type)::text = 'payment_reminder'::text)"
    t.index ["group_id"], name: "index_notifications_on_group_id"
    t.index ["notifiable_type", "notifiable_id"], name: "index_notifications_on_notifiable"
    t.index ["user_id", "read_at", "created_at"], name: "index_notifications_on_user_id_and_read_at_and_created_at"
    t.index ["user_id"], name: "index_notifications_on_user_id"
  end

  create_table "push_subscriptions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.text "auth_key", null: false
    t.datetime "created_at", null: false
    t.text "endpoint", null: false
    t.datetime "last_used_at"
    t.text "p256dh_key", null: false
    t.datetime "updated_at", null: false
    t.text "user_agent"
    t.uuid "user_id", null: false
    t.index ["endpoint"], name: "index_push_subscriptions_on_endpoint", unique: true
    t.index ["user_id"], name: "index_push_subscriptions_on_user_id"
  end

  create_table "settlement_attempts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.decimal "amount", precision: 14, scale: 2, null: false
    t.datetime "created_at", null: false
    t.date "date", null: false
    t.uuid "group_id", null: false
    t.text "note"
    t.uuid "settlement_id"
    t.string "status", default: "pending", null: false
    t.uuid "to_user_id", null: false
    t.datetime "updated_at", null: false
    t.uuid "user_id", null: false
    t.index ["group_id", "user_id"], name: "index_pending_settlement_attempt_per_payer", unique: true, where: "((status)::text = 'pending'::text)"
    t.index ["group_id"], name: "index_settlement_attempts_on_group_id"
    t.index ["settlement_id"], name: "index_settlement_attempts_on_settlement_id", unique: true
    t.index ["to_user_id"], name: "index_settlement_attempts_on_to_user_id"
    t.index ["user_id"], name: "index_settlement_attempts_on_user_id"
    t.check_constraint "amount > 0::numeric", name: "settlement_attempt_positive_amount"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying, 'recorded'::character varying, 'cancelled'::character varying]::text[])", name: "settlement_attempt_status"
  end

  create_table "settlements", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.decimal "amount"
    t.datetime "created_at", null: false
    t.date "date"
    t.uuid "from_user_id", null: false
    t.uuid "group_id", null: false
    t.text "note"
    t.uuid "to_user_id", null: false
    t.datetime "updated_at", null: false
    t.index ["from_user_id"], name: "index_settlements_on_from_user_id"
    t.index ["group_id"], name: "index_settlements_on_group_id"
    t.index ["to_user_id"], name: "index_settlements_on_to_user_id"
  end

  create_table "users", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "avatar_url"
    t.text "bank_account_holder_name"
    t.text "bank_account_number"
    t.text "bank_ifsc"
    t.text "bank_name"
    t.datetime "created_at", null: false
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.boolean "is_guest", default: false, null: false
    t.string "name"
    t.string "normalized_phone"
    t.boolean "notify_expense_created", default: true, null: false
    t.boolean "notify_expense_deleted", default: true, null: false
    t.boolean "notify_expense_updated", default: true, null: false
    t.boolean "notify_group_member_added", default: true, null: false
    t.boolean "notify_payment_reminder", default: true, null: false
    t.boolean "notify_settlement_created", default: true, null: false
    t.boolean "notify_settlement_deleted", default: true, null: false
    t.string "phone"
    t.datetime "remember_created_at"
    t.datetime "reset_password_sent_at"
    t.string "reset_password_token"
    t.datetime "updated_at", null: false
    t.text "upi_id"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["normalized_phone"], name: "index_users_on_normalized_phone", unique: true, where: "(normalized_phone IS NOT NULL)"
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "expense_splits", "expenses"
  add_foreign_key "expense_splits", "users"
  add_foreign_key "expenses", "groups"
  add_foreign_key "expenses", "users", column: "created_by_id"
  add_foreign_key "expenses", "users", column: "paid_by_id"
  add_foreign_key "group_invites", "groups"
  add_foreign_key "group_invites", "users", column: "created_by_id"
  add_foreign_key "group_memberships", "groups"
  add_foreign_key "group_memberships", "users"
  add_foreign_key "groups", "users", column: "created_by_id"
  add_foreign_key "notifications", "groups", on_delete: :nullify
  add_foreign_key "notifications", "users"
  add_foreign_key "notifications", "users", column: "actor_id", on_delete: :nullify
  add_foreign_key "push_subscriptions", "users"
  add_foreign_key "settlement_attempts", "groups"
  add_foreign_key "settlement_attempts", "settlements", on_delete: :nullify
  add_foreign_key "settlement_attempts", "users"
  add_foreign_key "settlement_attempts", "users", column: "to_user_id"
  add_foreign_key "settlements", "groups"
  add_foreign_key "settlements", "users", column: "from_user_id"
  add_foreign_key "settlements", "users", column: "to_user_id"
end
