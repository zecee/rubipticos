class AddPointsToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :points, :integer, default: 0, null: false
  end
end
