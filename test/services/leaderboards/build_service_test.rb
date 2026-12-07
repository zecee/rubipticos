require "test_helper"

class Leaderboards::BuildServiceTest < ActiveSupport::TestCase
  setup do
    @now = Time.zone.local(2026, 12, 9, 12)
    @alice = Player.create!(name: "Alice")
    @bob = Player.create!(name: "Bob")
  end

  test "orders saved points and breaks ties using the average time" do
    add_solve(@alice, points: 80, seconds: 60)
    add_solve(@alice, points: 120, seconds: 120, hints: 1)
    add_solve(@bob, points: 200, seconds: 80)
    empty = Player.create!(name: "Sin partidas")

    result = build

    assert_equal [ @bob.id, @alice.id, empty.id ], result.rows.map(&:player_id)
    assert_equal [ 1, 2, 3 ], result.rows.map(&:position)
    alice = result.rows.find { |row| row.player_id == @alice.id }
    assert_equal 200, alice.points
    assert_equal 2, alice.solved_count
    assert_in_delta 90, alice.average_seconds, 0.001
    assert_equal 50, alice.unhinted_percentage
    assert_equal 1, alice.current_streak
    assert_nil result.rows.last.average_seconds
    assert_nil result.rows.last.unhinted_percentage
    assert_equal 0, result.rows.last.points
  end

  test "uses a stable player id order when points and times tie" do
    add_solve(@alice)
    add_solve(@bob)

    assert_equal [ @alice.id, @bob.id ], build.rows.map(&:player_id)
  end

  test "week boundaries use local resolution time rather than UTC or start time" do
    monday = @now.beginning_of_week(:monday)
    add_solve(@alice, points: 100, at: monday - 1.second)
    add_solve(@alice, points: 200, at: monday)
    add_solve(@alice, points: 300, at: @now + 1.second)

    weekly = build.rows.find { |row| row.player_id == @alice.id }
    historical = build(period: "historical").rows.find { |row| row.player_id == @alice.id }

    assert_equal 200, weekly.points
    assert_equal 1, weekly.solved_count
    assert_equal 300, historical.points
    assert_equal 2, historical.solved_count
  end

  test "uses the later of week start and reset while preserving all-time streaks" do
    add_solve(@alice, points: 100, at: @now - 2.days)
    add_solve(@alice, points: 100, at: @now - 1.day - 1.second)
    last = add_solve(@alice, points: 200, at: @now)
    AppSetting.instance.update!(leaderboard_reset_at: @now - 1.day)

    %w[weekly historical].each do |period|
      result = build(period: period)
      alice = result.rows.find { |row| row.player_id == @alice.id }
      assert_equal 200, alice.points
      assert_equal 1, alice.solved_count
      assert_equal 3, alice.current_streak
      assert_equal 3, alice.best_streak
      assert_equal @now - 1.day, result.since
    end
    assert_equal 200, last.reload.points

    AppSetting.instance.update!(leaderboard_reset_at: @now - 10.days)
    assert_equal @now.beginning_of_week(:monday), build.since
    assert_equal @now - 10.days, build(period: "historical").since
  end

  test "difficulty filters points counts averages and hints but not streaks" do
    add_solve(@alice, points: 100, at: @now - 1.day, seconds: 30)
    add_solve(@alice, points: 300, difficulty: "medio", hints: 2, seconds: 120)
    add_solve(@bob, points: 200)

    easy = build(difficulty: "facil")
    assert_equal [ @bob.id, @alice.id ], easy.rows.map(&:player_id)
    alice = easy.rows.last
    assert_equal 100, alice.points
    assert_equal 1, alice.solved_count
    assert_in_delta 30, alice.average_seconds, 0.001
    assert_equal 100, alice.unhinted_percentage
    assert_equal 2, alice.current_streak
    assert_equal 2, alice.best_streak

    medium = build(difficulty: "medio").rows.first
    assert_equal @alice.id, medium.player_id
    assert_equal 300, medium.points
    assert_equal 0, medium.unhinted_percentage
  end

  test "unsolved games and cryptic activation do not alter solved statistics" do
    solved = add_solve(@alice, points: 150)
    solved.cryptic.change_activation!(false)
    [ :prepared, :in_progress, :surrendered, :failed ].each_with_index do |status, index|
      player = Player.create!(name: "Unsolved #{index}")
      game = player.games.create!(cryptic: cryptics(:easy))
      game.start! unless status == :prepared
      game.surrender! if status == :surrendered
      5.times { game.answer!(answer: "incorrecta") } if status == :failed
    end

    result = build
    assert_equal @alice.id, result.rows.first.player_id
    assert_equal 150, result.rows.first.points
    assert_equal 1, result.rows.first.solved_count
    result.rows.drop(1).each do |row|
      assert_equal 0, row.points
      assert_equal 0, row.solved_count
    end
  end

  test "blocked players are excluded from every tab and cannot get an own row" do
    add_solve(@alice, points: 1000)
    add_solve(@bob, points: 100)
    @alice.block!

    Leaderboards::BuildService::PERIODS.each do |period|
      result = build(period: period, player: @alice)
      assert_equal [ @bob.id ], result.rows.map(&:player_id)
      assert_equal 1, result.rows.first.position
      assert_nil result.current_player_row
    end
  end

  test "returns top twenty and the actual rank of a player outside it" do
    players = 23.times.map do |index|
      player = Player.create!(name: "Ranked #{index}")
      add_solve(player, points: (23 - index) * 10)
      player
    end

    %w[weekly historical streaks].each do |period|
      result = build(period: period, player: players.last)
      assert_equal players.first(20).map(&:id), result.rows.map(&:player_id)
      assert_equal players.last.id, result.current_player_row.player_id
      assert_equal 23, result.current_player_row.position
      assert_equal 10, result.current_player_row.points
    end

    assert_nil build(player: players.first).current_player_row
    assert_nil build.current_player_row
  end

  test "active streaks outrank expired records and count each day only once" do
    5.times { |index| add_solve(@alice, at: @now - (index + 4).days, points: 1000) }
    add_solve(@bob, at: @now - 1.day, difficulty: "medio")
    add_solve(@bob, at: @now - 1.day)
    add_solve(@bob)
    AppSetting.instance.update!(leaderboard_reset_at: @now)

    result = build(period: "streaks", difficulty: "avanzado")
    assert_nil result.difficulty
    assert_equal [ @bob.id, @alice.id ], result.rows.map(&:player_id)
    assert_equal 2, result.rows.first.current_streak
    assert_equal 2, result.rows.first.best_streak
    assert_equal 0, result.rows.last.current_streak
    assert_equal 5, result.rows.last.best_streak
  end

  test "streaks expire after a day without solving" do
    add_solve(@alice)
    row = build(period: "streaks", now: @now + 2.days).rows.find { |entry| entry.player_id == @alice.id }

    assert_equal 0, row.current_streak
    assert_equal 1, row.best_streak
  end

  test "invalid filters fall back without being interpolated into SQL" do
    result = build(period: "weekly; DROP TABLE players", difficulty: "other")

    assert_equal "weekly", result.period
    assert_nil result.difficulty
    assert_equal 2, Player.count
  end

  test "every tab uses a bounded number of simple queries with many players" do
    25.times { |index| add_solve(Player.create!(name: "Batch #{index}")) }
    AppSetting.instance
    queries = []
    subscriber = ->(event) { queries << event.payload[:sql] if event.payload[:sql].match?(/\A(?:SELECT|WITH)/i) }

    Leaderboards::BuildService::PERIODS.each do |period|
      queries.clear
      ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") { build(period: period, player: @alice) }

      assert_operator queries.length, :<=, 4
      assert queries.none? { |sql| sql.match?(/ROW_NUMBER|GROUP BY|\b(?:SUM|AVG|COUNT)\s*\(/i) }
    end
  end

  test "ranks precise average times without rounding them first" do
    add_solve(@alice, seconds: 60.9)
    add_solve(@bob, seconds: 60.1)

    assert_equal [ @bob.id, @alice.id ], build.rows.map(&:player_id)
  end

  private

  def build(**options)
    Leaderboards::BuildService.new(now: @now, **options).call
  end

  def add_solve(player, points: 100, seconds: 60, at: @now, hints: 0, difficulty: "facil")
    cryptic = cryptics(:easy).dup
    cryptic.update!(external_id: "leaderboard-#{Cryptic.count}", difficulty: difficulty)
    player.games.create!(cryptic: cryptic, status: :solved, points: points, hints_used: hints,
      attempts_count: 1, started_at: at - seconds.seconds, solved_at: at, finished_at: at)
  end
end
