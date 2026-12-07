require "test_helper"

class LeaderboardsHelperTest < ActionView::TestCase
  test "times handle missing results minutes hours and display-only rounding" do
    assert_equal "—", leaderboard_time(nil)
    assert_equal "0:00", leaderboard_time(0)
    assert_equal "1:00", leaderboard_time(59.6)
    assert_equal "2:05", leaderboard_time(125)
    assert_equal "1:02:03", leaderboard_time(3723)
  end

  test "percentages distinguish no solves from zero percent without hints" do
    assert_equal "—", leaderboard_percentage(nil)
    assert_equal "0 %", leaderboard_percentage(0)
    assert_equal "67 %", leaderboard_percentage(66.666)
  end

  test "a best streak badge carries the number of days" do
    assert_equal "—", leaderboard_streak_badge(0)
    assert_dom_equal '<span class="streak-badge" title="Mejor racha histórica">1 día</span>', leaderboard_streak_badge(1)
    assert_dom_equal '<span class="streak-badge" title="Mejor racha histórica">12 días</span>', leaderboard_streak_badge(12)
  end
end
