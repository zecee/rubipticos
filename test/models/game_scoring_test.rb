require "test_helper"

class GameScoringTest < ActiveSupport::TestCase
  setup do
    @player = Player.create!(name: "Jugador")
    @game = @player.games.create!(cryptic: cryptics(:medium))
  end

  test "resolution stores the statement example including today's streak and real hints" do
    today = Time.zone.local(2026, 12, 6, 12)
    3.downto(1) { |days| add_solved_game(at: today - days.days) }
    @player.solved_games.load

    travel_to today do
      @game.start!
      @game.reveal_hint!
      @game.answer!(answer: "incorrecta")
      travel 240.seconds
      @game.answer!(answer: "TORO")

      assert_equal 144, @game.reload.points
      assert_equal 240, @game.elapsed_seconds
      assert_equal 4, @player.reload.current_streak
      assert_equal 2, @game.attempts_count
    end
  end

  test "all solves on the same day use the same streak bonus even with preloaded history" do
    today = Time.zone.local(2026, 12, 6, 12)
    add_solved_game(at: today - 1.day)

    travel_to today do
      @game.start!.answer!(answer: "TORO")
      assert_equal 220, @game.reload.points

      next_game = @player.games.create!(cryptic: duplicate_cryptic)
      @player.solved_games.load
      next_game.start!.answer!(answer: "TORO")

      assert_equal 220, next_game.reload.points
      assert_equal 2, @player.reload.current_streak
    end
  end

  test "a missed day restarts the scoring streak and no points are awarded before solving" do
    today = Time.zone.local(2026, 12, 6, 12)
    add_solved_game(at: today - 3.days)
    add_solved_game(at: today - 2.days)

    travel_to today do
      assert_equal 0, @game.points
      @game.start!.answer!(answer: "incorrecta")
      assert_equal 0, @game.reload.points
      @game.answer!(answer: "TORO")
      assert_equal 210, @game.reload.points
      assert_equal 1, @player.reload.current_streak
    end
  end

  test "a game crossing local midnight counts the date of resolution for its streak" do
    add_solved_game(at: Time.zone.local(2026, 12, 5, 12))

    travel_to Time.zone.local(2026, 12, 5, 23, 59, 50) do
      @game.start!
      travel 20.seconds
      @game.answer!(answer: "TORO")

      assert_equal Date.new(2026, 12, 6), @game.solved_at.in_time_zone.to_date
      assert_equal 220, @game.reload.points
    end
  end

  test "resolution uses current rules and repeated requests never recalculate stored points" do
    freeze_time do
      @game.start!.reveal_hint!
      stale = Game.find(@game.id)
      puzzle_type_scores(:oculta).update!(points: 300)
      difficulty_multipliers(:medio).update!(multiplier: 1.5)
      @game.answer!(answer: "TORO")
      assert_equal 378, @game.reload.points
      result = @game.attributes

      puzzle_type_scores(:oculta).update!(points: 1000)
      difficulty_multipliers(:medio).update!(multiplier: 5)
      travel 1.day
      assert_raises(Game::InvalidTransition) { stale.answer!(answer: "TORO") }
      assert_raises(Game::InvalidTransition) { stale.surrender! }
      assert_raises(Game::InvalidTransition) { stale.reveal_hint! }
      stale.start!

      assert_equal result, @game.reload.attributes
    end
  end

  test "a solved game keeps the minimum score even after hours and four hints" do
    puzzle_type_scores(:oculta).update!(points: 10)
    difficulty_multipliers(:medio).update!(multiplier: 1)

    freeze_time do
      @game.start!
      4.times { @game.reveal_hint! }
      travel 10.hours
      @game.answer!(answer: "TORO")
      assert_equal 10, @game.reload.points
    end
  end

  test "a scoring error rolls back the attempt and the entire result" do
    @game.start!
    original = @game.reload.attributes
    puzzle_type_scores(:oculta).destroy!

    assert_raises(ActiveRecord::RecordNotFound) { @game.answer!(answer: "TORO") }
    assert_equal original, @game.reload.attributes
    assert_equal 0, @player.reload.current_streak
    assert_equal 0, @player.total_points
  end

  test "points validation follows the outcome and the database requires points" do
    [ nil, -1, 1, 1.5 ].each do |points|
      assert_not @game.update(points: points)
      assert @game.errors[:points].any?
      @game.reload
    end
    assert_raises(ActiveRecord::NotNullViolation) { @game.update_columns(points: nil) }
    @game.reload

    @game.start!.answer!(answer: "TORO")
    [ nil, -1, 0, 9, 10.5 ].each do |points|
      assert_not @game.update(points: points)
      assert @game.errors[:points].any?
      @game.reload
    end
  end

  private

  def duplicate_cryptic
    cryptics(:medium).dup.tap do |cryptic|
      cryptic.update!(external_id: "scoring-#{Cryptic.count}")
    end
  end

  def add_solved_game(at:)
    @player.games.create!(
      cryptic: duplicate_cryptic, status: :solved, started_at: at - 30.seconds,
      finished_at: at, solved_at: at, attempts_count: 1, points: 210
    )
  end
end
