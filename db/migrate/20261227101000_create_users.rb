class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :discord_id, null: false
      t.timestamps
    end
    add_index :users, :discord_id, unique: true
  end
end
