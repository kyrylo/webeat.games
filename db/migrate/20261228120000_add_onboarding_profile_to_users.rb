class AddOnboardingProfileToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :nickname, :string
    add_column :users, :gender, :string
    add_column :users, :country, :string
    add_column :users, :onboarding_completed_at, :datetime
    add_index :users, "lower(nickname)", unique: true, name: "index_users_on_lower_nickname",
      where: "nickname IS NOT NULL"
  end
end
