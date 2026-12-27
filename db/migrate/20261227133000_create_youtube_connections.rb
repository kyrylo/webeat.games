class CreateYoutubeConnections < ActiveRecord::Migration[8.1]
  def change
    create_table :youtube_connections do |t|
      t.references :user, null: false, foreign_key: true, index: { unique: true }
      t.string :status, null: false
      t.string :channel_id
      t.string :channel_title
      t.datetime :checked_at
      t.datetime :expires_at
      t.string :browser_session_id
      t.string :oauth_state
      t.string :pkce_verifier
      t.text :encrypted_refresh_token
      t.datetime :revocation_started_at
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
  end
end
