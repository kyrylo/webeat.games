class AddGoogleSignInToUsers < ActiveRecord::Migration[8.1]
  def change
    change_column_null :users, :discord_id, true
    add_column :users, :google_id, :string
    add_index :users, :google_id, unique: true
  end
end
