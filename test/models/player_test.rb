require "test_helper"

class PlayerTest < ActiveSupport::TestCase
  test "pending game returns the players prepared or in-progress game" do
    player = Player.create!(name: "Jugador")
    other = Player.create!(name: "Otro jugador")
    other.games.create!(cryptic: cryptics(:easy))
    assert_nil player.pending_game

    game = player.games.create!(cryptic: cryptics(:easy))
    assert_equal game, player.pending_game
    game.start!
    assert_equal game, player.pending_game
  end

  test "trims exterior whitespace without restricting characters or interior spaces" do
    player = Player.create!(name: " \tÁna María-猫!\u00a0")

    assert_equal "Ána María-猫!", player.name
    assert_equal "ána maría-猫!", player.name_key
  end

  test "requires a name between three and twenty characters after trimming" do
    [ nil, "   ", " ab ", "a" * 21 ].each do |name|
      player = Player.new(name: name)
      assert_not player.valid?, "Expected #{name.inspect} to be invalid"
      assert player.errors[:name].any?
    end

    [ "abc", "á" * 20 ].each do |name|
      assert Player.new(name: name).valid?
    end
  end

  test "names are unique regardless of case including accented letters" do
    Player.create!(name: "ÁLVARO")
    player = Player.new(name: " álvaro ")

    assert_not player.valid?
    assert player.errors.of_kind?(:name_key, :taken)
  end

  test "suggestion is available and fits the limit even with existing suffixes" do
    name = "Á" * 20
    Player.create!(name: name)
    Player.create!(name: "#{'á' * 18}_2")
    player = Player.new(name: name.downcase)
    player.valid?

    assert_equal "#{'á' * 18}_3", player.name_suggestion
    assert Player.new(name: player.name_suggestion).valid?
    assert_equal name.downcase, player.name
  end

  test "only a digest is stored and raw tokens authenticate after reload" do
    player = Player.create!(name: "Pedrito")
    token = player.identity_token

    assert_match(/\A[A-Za-z0-9_-]{43}\z/, token)
    assert_equal Digest::SHA256.hexdigest(token), player.token_digest
    assert_equal player, Player.from_identity_token(token)
    assert_nil Player.find(player.id).identity_token
    assert_nil Player.from_identity_token("not-a-token")
    assert_nil Player.from_identity_token(SecureRandom.urlsafe_base64(32))
    assert_nil Player.from_identity_token(nil)
  end

  test "renaming preserves the player and token" do
    player = Player.create!(name: "Pedrito")
    token = player.identity_token
    id = player.id

    player.update!(name: "Pedro")

    assert_equal id, Player.from_identity_token(token).id
    assert_equal "Pedro", player.reload.name
  end

  test "database rejects duplicate normalized names even without validation" do
    Player.create!(name: "Pedrito")
    duplicate = Player.new(name: "PEDRITO")
    duplicate.valid?

    assert_raises(ActiveRecord::RecordNotUnique) { duplicate.save!(validate: false) }
  end

  test "rejects missing or invalid token digests through model validation" do
    player = Player.create!(name: "Pedrito")

    [ nil, "", "short", "a" * 65 ].each do |digest|
      assert_not player.update(token_digest: digest)
      assert player.errors[:token_digest].any?
    end
  end

  test "database rejects duplicate token digests" do
    player = Player.create!(name: "Pedrito")
    other = Player.create!(name: "María")

    assert_raises(ActiveRecord::RecordNotUnique) { other.update_columns(token_digest: player.token_digest) }
  end

  test "creation collision after validation becomes a friendly name error" do
    player = Player.new(name: "PEDRITO")
    assert player.valid?
    Player.create!(name: "Pedrito")
    # Simulate validation having completed before the competing write.
    player.define_singleton_method(:valid?) { |*| true }

    assert_no_difference "Player.count" do
      assert_not player.save_with_name_conflict
    end
    assert player.errors.of_kind?(:name_key, :taken)
    assert_equal "PEDRITO_2", player.name_suggestion
  end

  test "rename collision after validation leaves the original name and identity intact" do
    player = Player.create!(name: "María")
    token = player.identity_token
    player.name = "PEDRITO"
    assert player.valid?
    Player.create!(name: "Pedrito")
    player.define_singleton_method(:valid?) { |*| true }

    assert_not player.save_with_name_conflict
    assert player.errors.of_kind?(:name_key, :taken)
    assert_equal "María", player.reload.name
    assert_equal player, Player.from_identity_token(token)
  end

  test "block hides the player from the unblocked scope until unblocked" do
    player = Player.create!(name: "Ofensivo")

    player.block!

    assert player.blocked?
    assert_includes Player.blocked, player
    assert_not_includes Player.unblocked, player

    player.unblock!

    assert_not player.blocked?
    assert_includes Player.unblocked, player
  end

  test "blocking twice keeps the original block time" do
    player = Player.create!(name: "Ofensivo")
    player.block!
    blocked_at = player.blocked_at

    travel 1.hour do
      player.block!
    end

    assert_equal blocked_at, player.reload.blocked_at
  end

  test "current streak counts consecutive solved days ending today" do
    player = player_with_solved_days(0, 1, 2, 4)

    assert_equal 3, player.current_streak(today: today)
  end

  test "current streak stays alive when the last solve was yesterday" do
    player = player_with_solved_days(1, 2)

    assert_equal 2, player.current_streak(today: today)
  end

  test "current streak is lost after a day without solving" do
    player = player_with_solved_days(2, 3)

    assert_equal 0, player.current_streak(today: today)
  end

  test "several solves on the same day count once" do
    player = player_with_solved_days(0, 0, 1)

    assert_equal 2, player.current_streak(today: today)
  end

  test "unsolved games do not count for the streak" do
    player = Player.create!(name: "Jugador")
    player.games.create!(cryptic: cryptics(:easy)).start!

    assert_equal 0, player.current_streak(today: today)
  end

  test "total points sums stored results and can filter by a reset timestamp" do
    player = player_with_solved_days(2, 1, 0)
    other = Player.create!(name: "Otro jugador")
    other.games.create!(cryptic: cryptics(:easy)).start!.answer!(answer: "SECRETO")
    since = (today - 1).in_time_zone.change(hour: 12)

    assert_equal 315, player.total_points
    assert_equal 210, player.total_points(since: since)
    assert_equal 0, player.total_points(since: today.tomorrow.in_time_zone)
    assert_equal 3, player.games.count
  end

  test "ranked orders by points descending, counting only games solved since the reset" do
    veteran = player_with_solved_days(3, 2, 1, 0)
    newcomer = Player.create!(name: "Nuevo")
    newcomer.games.create!(cryptic: cryptics(:easy)).start!.answer!(answer: "SECRETO")
    newcomer.games.create!(cryptic: cryptics(:medium)).start!.answer!(answer: "TORO")
    idle = Player.create!(name: "Abel")
    idle.games.create!(cryptic: cryptics(:easy)).start!
    empty = Player.create!(name: "Zoe")

    assert_equal [ veteran, newcomer, idle, empty ], Player.ranked.to_a
    assert_equal [ newcomer, idle, veteran, empty ], Player.ranked(since: today.tomorrow.in_time_zone).to_a
  end

  test "best streak remembers the longest run even when the current run is shorter" do
    player = player_with_solved_days(0, 1, 3, 4, 5, 6)

    assert_equal 2, player.current_streak(today: today)
    assert_equal 4, player.best_streak(today: today)
  end

  test "best streak survives expiration and repeated solves count a day only once" do
    player = player_with_solved_days(2, 2, 3, 4)

    assert_equal 0, player.current_streak(today: today)
    assert_equal 3, player.best_streak(today: today)
    assert_equal 0, Player.create!(name: "Sin racha").best_streak(today: today)
  end

  test "streak projection includes today and ignores future dates" do
    stats = Player.streak_stats(dates: [ today.tomorrow, today, today.yesterday ], today: today)

    assert_equal 2, stats.current
    assert_equal 2, stats.best
  end

  test "streak summary obtains current and best streak with one date query" do
    player = player_with_solved_days(0, 1, 3, 4, 5)
    queries = []
    summary = nil
    subscriber = ->(event) { queries << event.payload[:sql] if event.payload[:sql].match?(/\ASELECT/i) }

    ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") do
      summary = player.streak_summary(today: today)
    end

    assert_equal 2, summary.current
    assert_equal 3, summary.best
    assert_equal 1, queries.size
  end

  test "streaks and points reuse preloaded solved games without additional queries" do
    player = player_with_solved_days(0, 1, 2)
    player.solved_games.load
    queries = []
    subscriber = ->(event) { queries << event.payload[:sql] if event.payload[:sql].match?(/\ASELECT/i) }

    ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") do
      assert_equal Player::StreakStats.new(current: 3, best: 3), player.streak_summary(today: today)
      assert_equal 3, player.current_streak(today: today)
      assert_equal 3, player.best_streak(today: today)
      assert_equal 210, player.total_points(since: today.yesterday.in_time_zone)
    end

    assert_empty queries
  end

  private

  def today
    Date.new(2026, 11, 25)
  end

  def player_with_solved_days(*days_ago)
    player = Player.create!(name: "Racha")
    days_ago.each_with_index do |days, index|
      cryptic = cryptics(:easy).dup.tap { |copy| copy.update!(external_id: "streak-#{index}") }
      finished_at = (today - days).in_time_zone.change(hour: 12)
      player.games.create!(cryptic: cryptic, status: :solved, attempts_count: 1, points: 105,
        started_at: finished_at - 30.seconds, finished_at: finished_at, solved_at: finished_at)
    end
    player
  end
end
