require "test_helper"

class Games::AnswerServiceTest < ActiveSupport::TestCase
  setup do
    @game = Player.create!(name: "Jugador").games.create!(cryptic: cryptics(:easy))
  end

  test "returns a successful game result for correct and incorrect guesses" do
    @game.start!
    result = Games::AnswerService.new(game: @game, answer: "incorrecta").call
    assert_predicate result, :success?
    assert_equal @game, result.value
    assert_nil result.error
    assert_predicate result.value, :in_progress?
    assert_equal 1, @game.reload.attempts_count

    result = Games::AnswerService.new(game: @game, answer: "SECRETO").call
    assert_predicate result, :success?
    assert_predicate result.value, :solved?
    assert_equal 2, @game.reload.attempts_count
  end

  test "returns a form error without consuming an attempt for an empty normalized answer" do
    @game.start!
    result = Games::AnswerService.new(game: @game, answer: "123 !?").call
    assert_not result.success?
    assert_nil result.value
    assert_equal "Escribí una respuesta con letras. No se consumió ningún intento.", result.error
    assert_equal 0, @game.reload.attempts_count
  end

  test "returns a transition error before starting and after finishing without changing the game" do
    result = Games::AnswerService.new(game: @game, answer: "SECRETO").call
    assert_not result.success?
    assert_equal "Solo podés responder o rendirte en una partida en curso.", result.error
    assert_predicate @game.reload, :prepared?

    @game.start!.surrender!
    attributes = @game.reload.attributes
    result = Games::AnswerService.new(game: @game, answer: "SECRETO").call
    assert_not result.success?
    assert_nil result.value
    assert_equal "Solo podés responder o rendirte en una partida en curso.", result.error
    assert_equal attributes, @game.reload.attributes
  end
end
