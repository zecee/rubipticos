require "test_helper"

class LeaderboardScopesTest < ActiveSupport::TestCase
  setup do
    @now = Time.zone.local(2026, 12, 9, 12)
    @alice = Player.create!(name: "Alice")
    @bob = Player.create!(name: "Bob")
  end

  test "game filters remain chainable with optional values and use resolution boundaries" do
    old = add_solve(@alice, at: @now - 2.days)
    current = add_solve(@alice, at: @now - 1.day)
    add_solve(@alice, difficulty: "medio")
    add_solve(@alice, at: @now + 1.second)

    unfiltered = Game.solved.resolved_since(nil).resolved_until(nil).with_difficulty("")
    assert_kind_of ActiveRecord::Relation, unfiltered
    assert_equal 4, unfiltered.count

    filtered = Game.solved.resolved_since(@now - 1.day).resolved_until(@now).with_difficulty("facil")
    assert_equal [ current ], filtered.to_a
    assert_equal [ old, current ], Game.solved.with_difficulty("facil").resolved_until(@now).order(:solved_at).to_a
  end

  test "batched streaks use local dates and include empty histories without future solves" do
    add_solve(@alice, at: @now.beginning_of_day - 1.minute)
    add_solve(@alice, at: @now)
    add_solve(@alice, at: @now, difficulty: "medio")
    add_solve(@alice, at: @now + 1.day)
    add_solve(Player.create!(name: "Otro jugador"), at: @now)

    streaks = Player.streaks_for(player_ids: [ @alice.id, @bob.id ], now: @now)

    assert_equal [ @alice.id, @bob.id ], streaks.keys
    assert_equal Player::StreakStats.new(current: 2, best: 2), streaks.fetch(@alice.id)
    assert_equal Player::StreakStats.new(current: 0, best: 0), streaks.fetch(@bob.id)
    assert_empty Player.streaks_for(player_ids: [], now: @now)
  end

  private

  def add_solve(player, at: @now, difficulty: "facil", points: 100, seconds: 60, hints: 0)
    cryptic = cryptics(:easy).dup
    cryptic.update!(external_id: "scopes-#{Cryptic.count}", difficulty: difficulty)
    player.games.create!(cryptic: cryptic, status: :solved, points: points, hints_used: hints,
      attempts_count: 1, started_at: at - seconds.seconds, solved_at: at, finished_at: at)
  end
end
