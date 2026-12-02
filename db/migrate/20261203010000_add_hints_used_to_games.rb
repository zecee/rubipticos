class AddHintsUsedToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :hints_used, :integer, default: 0, null: false
    add_check_constraint :games, "hints_used BETWEEN 0 AND 4", name: "games_hints_used_range"
  end
end
