require "test_helper"

class Leaderboards::OrderingTest < ActiveSupport::TestCase
  test "points order uses score then precise time then player id regardless of streak" do
    rows = [
      row(id: 4, points: 200, average_seconds: 60.9),
      row(id: 3, points: 200, average_seconds: 60.1),
      row(id: 2, points: 200, average_seconds: 60.1),
      row(id: 1, points: 100, average_seconds: 1, current_streak: 10),
      row(id: 5, points: 300, average_seconds: 120)
    ]
    ordering = Leaderboards::Ordering::Points.new

    assert_equal [ 5, 2, 3, 4, 1 ], rows.sort_by { |entry| ordering.key(entry) }.map(&:player_id)
  end

  test "a missing average sorts after a real zero and ties remain stable by id" do
    rows = [ row(id: 3, points: 0), row(id: 2, points: 0, average_seconds: 0), row(id: 1, points: 0) ]
    ordering = Leaderboards::Ordering::Points.new

    assert_equal [ 2, 1, 3 ], rows.sort_by { |entry| ordering.key(entry) }.map(&:player_id)
  end

  test "streaks order prioritizes the active streak and reuses all points tie breakers" do
    rows = [
      row(id: 1, points: 300, average_seconds: 10, current_streak: 1),
      row(id: 2, points: 100, average_seconds: 90, current_streak: 3),
      row(id: 3, points: 200, average_seconds: 20, current_streak: 3),
      row(id: 5, points: 200, average_seconds: 10, current_streak: 3),
      row(id: 4, points: 200, average_seconds: 10, current_streak: 3),
      row(id: 6, points: 1000, average_seconds: 1, best_streak: 30)
    ]
    ordering = Leaderboards::Ordering::Streaks.new

    assert_equal [ 4, 5, 3, 2, 1, 6 ], rows.sort_by { |entry| ordering.key(entry) }.map(&:player_id)
  end

  test "the streak decorator accepts another base ordering without changing its priority" do
    by_name = Class.new do
      def key(row)
        [ row.name ]
      end
    end.new
    rows = [
      row(id: 1, name: "Zoe", points: 300, current_streak: 2),
      row(id: 2, name: "Ana", points: 100, current_streak: 2),
      row(id: 3, name: "Zoe", points: 10, current_streak: 3)
    ]
    ordering = Leaderboards::Ordering::Streaks.new(base_ordering: by_name)

    assert_equal [ 3, 2, 1 ], rows.sort_by { |entry| ordering.key(entry) }.map(&:player_id)
  end

  private

  def row(id:, points:, average_seconds: nil, current_streak: 0, best_streak: 0, name: "Player #{id}")
    Leaderboards::Row.new(position: nil, player_id: id, name: name, points: points, solved_count: 0,
      average_seconds: average_seconds, unhinted_percentage: nil,
      current_streak: current_streak, best_streak: best_streak)
  end
end
