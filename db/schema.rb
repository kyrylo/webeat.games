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

ActiveRecord::Schema[8.1].define(version: 2026_12_28_130000) do
  create_table "users", force: :cascade do |t|
    t.string "discord_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "google_id"
    t.string "nickname"
    t.string "gender"
    t.string "country"
    t.datetime "onboarding_completed_at"
    t.string "onboarding_step"
    t.index "lower(nickname)", name: "index_users_on_lower_nickname", unique: true, where: "nickname IS NOT NULL"
    t.index ["discord_id"], name: "index_users_on_discord_id", unique: true
    t.index ["google_id"], name: "index_users_on_google_id", unique: true
  end

  create_table "youtube_connections", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "status", null: false
    t.string "channel_id"
    t.string "channel_title"
    t.datetime "checked_at"
    t.datetime "expires_at"
    t.string "browser_session_id"
    t.string "oauth_state"
    t.string "pkce_verifier"
    t.text "encrypted_refresh_token"
    t.datetime "revocation_started_at"
    t.integer "lock_version", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_youtube_connections_on_user_id", unique: true
  end

  add_foreign_key "youtube_connections", "users"
end
