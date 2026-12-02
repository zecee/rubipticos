class AddGameResults < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :attempts_count, :integer, default: 0, null: false
    add_column :games, :finished_at, :datetime
    add_check_constraint :games, "attempts_count BETWEEN 0 AND 5", name: "games_attempts_count_range"
  end
end
