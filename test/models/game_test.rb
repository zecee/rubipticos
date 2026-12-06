require "test_helper"

class GameTest < ActiveSupport::TestCase
  setup do
    @player = Player.create!(name: "Jugador")
    @game = @player.games.create!(cryptic: cryptics(:easy))
  end

  test "prepared games have no start time and starting stale copies preserves the first timestamp" do
    assert_predicate @game, :prepared?
    assert_equal "prepared", @game.reload.status
    assert_nil @game.started_at
    assert_nil @game.solved_at
    assert_equal 0, @game.elapsed_seconds
    stale_copy = Game.find(@game.id)

    freeze_time do
      @game.start!
      assert_predicate @game, :in_progress?
      assert_equal "in_progress", @game.reload.status
      assert_equal Time.current, @game.started_at
      assert_nil @game.solved_at
      travel 2.hours
      stale_copy.start!
      assert_equal @game.started_at, stale_copy.started_at
      assert_equal 7200, stale_copy.elapsed_seconds
    end
  end

  test "model requires valid state and a timestamp only for in-progress games" do
    assert_not @game.update(started_at: Time.current)
    assert @game.errors[:started_at].any?
    @game.reload
    assert_not @game.update(status: :in_progress)
    assert @game.errors[:started_at].any?
    @game.reload
    assert_not @game.update(status: "invented")
    assert @game.errors[:status].any?
  end

  test "enum exposes lowercase names and predicates while storing uppercase values" do
    Game.statuses.each do |name, database_value|
      @game.status = name
      assert_equal name, @game.status
      assert_equal name.upcase, database_value
      assert_equal database_value, @game.status_for_database
      assert_predicate @game, "#{name}?"
    end
    assert_equal "prepared", @game.reload.status
    assert_equal "PREPARED", @game.status_for_database
  end

  test "enum rejects unknown and mixed case states through validation" do
    [ nil, "", "invented", "Prepared", "In_Progress" ].each do |status|
      @game.status = status
      assert_not @game.valid?
      assert @game.errors[:status].any?
    end
    assert_equal "prepared", @game.reload.status
  end

  test "prepared and in-progress games cannot have a resolution timestamp" do
    assert_not @game.update(solved_at: Time.current)
    assert @game.errors[:solved_at].any?
    assert_nil @game.reload.solved_at

    @game.start!
    assert_not @game.update(solved_at: Time.current)
    assert @game.errors[:solved_at].any?
    assert_nil @game.reload.solved_at
  end

  test "database rejects two pending games even when validations are bypassed" do
    duplicate = @player.games.new(cryptic: cryptics(:medium))
    assert_not duplicate.valid?
    assert_raises(ActiveRecord::RecordNotUnique) { duplicate.save!(validate: false) }
    assert_equal 1, @player.games.count
  end

  test "database has independent unique indexes for pending players and played pairs" do
    indexes = Game.connection.indexes(:games)
    pair = indexes.find { |index| index.columns == %w[player_id cryptic_id] }
    assert pair.unique
    assert_nil pair.where
    pending = indexes.find { |index| index.name == "index_games_on_pending_player" }
    assert pending.unique
    assert_equal [ "player_id" ], pending.columns
    assert_match(/PREPARED.*IN_PROGRESS/, pending.where)

    duplicate = @player.games.new(cryptic: @game.cryptic)
    assert_not duplicate.valid?
    assert duplicate.errors[:cryptic_id].any?
    assert_raises(ActiveRecord::RecordNotUnique) { duplicate.save!(validate: false) }
  end

  test "database keeps required columns and checks the attempts range" do
    assert_equal %w[games_attempts_count_range games_hints_used_range],
      Game.connection.check_constraints(:games).map(&:name).sort
    [ { status: nil }, { player_id: nil }, { cryptic_id: nil },
      { attempts_count: nil }, { attempts_count: -1 }, { attempts_count: 6 } ].each do |attributes|
      assert_raises(ActiveRecord::StatementInvalid) { @game.update_columns(attributes) }
      @game.reload
    end
  end

  test "normalized answers consume an attempt and persist official time" do
    freeze_time do
      @game.start!
      travel 42.seconds
      @game.answer!(answer: " ¡SÉ cre-to! ")
      assert_predicate @game.reload, :solved?
      assert_equal 1, @game.attempts_count
      assert_equal @game.finished_at, @game.solved_at
      assert_equal 42, @game.elapsed_seconds
    end
    travel 1.day do
      assert_equal 42, @game.reload.elapsed_seconds
    end
  end

  test "decomposed accents normalize while decomposed enye stays distinct from n" do
    assert_equal "jamon", Cryptic.letters("JAMO\u0301N")
    assert_equal "ñandu", Cryptic.letters("N\u0303ANDU\u0301")
    @game.cryptic.update!(puzzle_type: "homofono", answer: "ÑANDÚ")
    @game.start!
    @game.answer!(answer: "nandu")
    assert_predicate @game.reload, :in_progress?
    @game.answer!(answer: "N\u0303ANDU\u0301")
    assert_predicate @game.reload, :solved?
    assert_equal 2, @game.attempts_count
  end

  test "empty or normalized empty answers never consume attempts" do
    @game.start!
    [ nil, "", "  ", "123 !?", "\u0301" ].each do |answer|
      assert_raises(Game::InvalidAnswer) { @game.answer!(answer: answer) }
      assert_equal 0, @game.reload.attempts_count
      assert_predicate @game, :in_progress?
    end
  end

  test "fifth correct answer wins and fifth incorrect answer fails" do
    @game.start!
    4.times do |index|
      @game.answer!(answer: "incorrecta")
      assert_predicate @game.reload, :in_progress?
      assert_equal index + 1, @game.attempts_count
      assert_nil @game.finished_at
    end
    @game.answer!(answer: @game.cryptic.answer)
    assert_predicate @game.reload, :solved?
    assert_equal 5, @game.attempts_count

    failed = @player.games.create!(cryptic: cryptics(:medium))
    failed.start!
    5.times { failed.answer!(answer: "incorrecta") }
    assert_equal "failed", failed.reload.status
    assert_equal 5, failed.attempts_count
    assert_equal 0, failed.points
    assert_not_nil failed.finished_at
    assert_nil failed.solved_at
  end

  test "surrender preserves attempts and final state cannot be overwritten by stale requests" do
    @game.start!
    @game.answer!(answer: "incorrecta")
    stale = Game.find(@game.id)
    @game.surrender!
    result = @game.reload.attributes
    assert_equal "surrendered", @game.status
    assert_equal 1, @game.attempts_count
    assert_equal 0, @game.points
    assert_nil @game.solved_at
    assert_not_nil @game.finished_at
    assert_raises(Game::InvalidTransition) { stale.answer!(answer: @game.cryptic.answer) }
    assert_raises(Game::InvalidTransition) { stale.surrender! }
    stale.start!
    assert_equal result, @game.reload.attributes
  end

  test "answers and surrender require start and solved results are immutable to later commands" do
    assert_raises(Game::InvalidTransition) { @game.answer!(answer: "SECRETO") }
    assert_raises(Game::InvalidTransition) { @game.surrender! }
    assert_equal 0, @game.reload.attempts_count
    @game.start!
    stale = Game.find(@game.id)
    @game.answer!(answer: "SECRETO")
    result = @game.reload.attributes
    assert_raises(Game::InvalidTransition) { stale.surrender! }
    assert_raises(Game::InvalidTransition) { stale.answer!(answer: "SECRETO") }
    assert_equal result, @game.reload.attributes
  end

  test "model enforces attempt counts and coherent result timestamps" do
    [ -1, 6, 1.5, nil, 1 ].each do |count|
      @game.attempts_count = count
      assert_not @game.valid?
    end
    @game.reload.start!
    @game.attempts_count = 5
    assert_not @game.valid?
    @game.reload.surrender!
    @game.finished_at = @game.started_at - 1.second
    assert_not @game.valid?
    @game.reload.solved_at = @game.finished_at
    assert_not @game.valid?
    @game.reload.assign_attributes(status: :solved, attempts_count: 1, points: 10, solved_at: @game.finished_at + 1.second)
    assert_not @game.valid?
    @game.solved_at = @game.finished_at
    assert @game.valid?
    @game.finished_at = nil
    assert_not @game.valid?
  end

  test "finished games remain valid with another pending game and never allow replay" do
    @game.start!.surrender!
    @player.games.create!(cryptic: cryptics(:medium))
    assert @game.reload.valid?
    duplicate = @player.games.new(cryptic: @game.cryptic)
    assert_not duplicate.valid?
    assert_raises(ActiveRecord::RecordNotUnique) { duplicate.save!(validate: false) }
  end

  test "associations and foreign keys prevent deleting players or cryptics with games" do
    [ @player, @game.cryptic ].each do |record|
      assert_raises(ActiveRecord::DeleteRestrictionError) { record.destroy! }
      assert_raises(ActiveRecord::InvalidForeignKey) { record.delete }
      assert record.class.exists?(record.id)
    end
    assert_raises(ActiveRecord::InvalidForeignKey) { @game.update_columns(player_id: -1) }
    assert_raises(ActiveRecord::InvalidForeignKey) { @game.update_columns(cryptic_id: -1) }
  end
end
