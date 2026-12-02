require "test_helper"

class GameHintsTest < ActiveSupport::TestCase
  setup do
    @game = Player.create!(name: "Jugador").games.create!(cryptic: cryptics(:medium))
  end

  test "hints start at zero and progress to four without changing attempts or start time" do
    assert_equal 0, @game.reload.hints_used
    assert_not @game.hints_available?
    @game.start!
    started_at = @game.started_at

    4.times do |index|
      assert_predicate @game, :hints_available?
      @game.reveal_hint!
      assert_equal index + 1, @game.reload.hints_used
      assert_equal 0, @game.attempts_count
      assert_equal started_at, @game.started_at
      assert_nil @game.finished_at
    end
    assert_not @game.hints_available?
    assert_raises(Game::HintsExhausted) { @game.reveal_hint! }
    assert_equal 4, @game.reload.hints_used
  end

  test "hints require an in progress game and stale copies cannot reveal after finishing" do
    assert_raises(Game::InvalidTransition) { @game.reveal_hint! }
    assert_equal 0, @game.reload.hints_used
    @game.start!.reveal_hint!
    stale = Game.find(@game.id)
    @game.surrender!
    attributes = @game.reload.attributes
    assert_raises(Game::InvalidTransition) { stale.reveal_hint! }
    assert_equal attributes, @game.reload.attributes
  end

  test "stale copies reload the hint count and cannot exceed four" do
    @game.start!
    stale = Game.find(@game.id)
    3.times { @game.reveal_hint! }
    stale.reveal_hint!
    assert_equal 4, @game.reload.hints_used
    assert_raises(Game::HintsExhausted) { @game.reveal_hint! }
    assert_equal 4, @game.reload.hints_used
  end

  test "solving or failing preserves hints and closes hint requests" do
    @game.start!.reveal_hint!
    @game.answer!(answer: "TORO")
    assert_equal 1, @game.reload.hints_used
    assert_raises(Game::InvalidTransition) { @game.reveal_hint! }

    failed = @game.player.games.create!(cryptic: cryptics(:easy))
    failed.start!.reveal_hint!
    5.times { failed.answer!(answer: "incorrecta") }
    assert_predicate failed.reload, :failed?
    assert_equal 1, failed.hints_used
    assert_raises(Game::InvalidTransition) { failed.reveal_hint! }
  end

  test "hint count is an integer in range and prepared games cannot have hints" do
    @game.hints_used = 1
    assert_not @game.valid?
    @game.reload.start!
    [ nil, -1, 5, 1.5 ].each do |count|
      @game.hints_used = count
      assert_not @game.valid?
      assert @game.errors[:hints_used].any?
    end
  end

  test "database enforces null and range constraints without model validation" do
    [ nil, -1, 5 ].each do |count|
      assert_raises(ActiveRecord::StatementInvalid) { @game.update_columns(hints_used: count) }
      assert_equal 0, @game.reload.hints_used
    end
  end

  test "persisted hint count can be passed to the existing scoring calculator" do
    @game.start!
    [ 210, 168, 126, 84, 42 ].each_with_index do |expected, index|
      @game.reveal_hint! if index.positive?
      points = Scoring::Calculate.new(
        cryptic: @game.cryptic, elapsed_seconds: 0,
        hints_used: @game.reload.hints_used, streak_days: 1
      ).call
      assert_equal expected, points
    end
  end
end
