require "test_helper"

class Leaderboards::StatisticsTest < ActiveSupport::TestCase
  GameResult = Data.define(:points, :started_at, :solved_at, :hints_used)

  test "sums saved points and averages precise durations before display rounding" do
    now = Time.zone.local(2026, 12, 9, 12)
    games = [
      GameResult.new(points: 100, started_at: now - 31.25.seconds, solved_at: now, hints_used: 0),
      GameResult.new(points: 200, started_at: now - 88.75.seconds, solved_at: now, hints_used: 2)
    ]
    statistics = Leaderboards::Statistics.new(games: games)

    assert_equal 300, statistics.points
    assert_equal 2, statistics.solved_count
    assert_equal 60.0, statistics.average_seconds
    assert_equal 50.0, statistics.unhinted_percentage
  end

  test "no solved games means zero points and no average or percentage" do
    statistics = Leaderboards::Statistics.new(games: [])

    assert_equal 0, statistics.points
    assert_equal 0, statistics.solved_count
    assert_nil statistics.average_seconds
    assert_nil statistics.unhinted_percentage
  end

  test "counts solves without hints rather than subtracting the number of hints" do
    now = Time.current
    games = [ 0, 0, 4 ].map do |hints|
      GameResult.new(points: 100, started_at: now - 60.seconds, solved_at: now, hints_used: hints)
    end

    assert_in_delta 100.0 * 2 / 3, Leaderboards::Statistics.new(games: games).unhinted_percentage
    assert_equal 100, Leaderboards::Statistics.new(games: games.first(2)).unhinted_percentage
    assert_equal 0, Leaderboards::Statistics.new(games: games.last(1)).unhinted_percentage
  end

  test "average durations can exceed a day without being truncated" do
    now = Time.current
    game = GameResult.new(points: 10, started_at: now - 30.hours, solved_at: now, hints_used: 4)

    assert_equal 30.hours, Leaderboards::Statistics.new(games: [ game ]).average_seconds
  end
end
