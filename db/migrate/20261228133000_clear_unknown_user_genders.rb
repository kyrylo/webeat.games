class ClearUnknownUserGenders < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      UPDATE users
      SET gender = NULL
      WHERE gender IS NOT NULL
        AND gender NOT IN ('Male', 'Female', 'Other')
    SQL
  end

  def down
  end
end
