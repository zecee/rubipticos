require "test_helper"

class Games::SurrenderServiceTest < ActiveSupport::TestCase
  setup do
    @game = Player.create!(name: "Jugador").games.create!(cryptic: cryptics(:easy))
  end

  test "returns the finished game on success" do
    @game.start!
    result = Games::SurrenderService.new(game: @game).call
    assert_predicate result, :success?
    assert_equal @game, result.value
    assert_nil result.error
    assert_predicate result.value, :surrendered?
    assert_not_nil @game.reload.finished_at
  end

  test "returns an error before starting or on a repeated surrender" do
    result = Games::SurrenderService.new(game: @game).call
    assert_not result.success?
    assert_nil result.value
    assert_equal "Solo podés responder o rendirte en una partida en curso.", result.error
    assert_predicate @game.reload, :prepared?

    @game.start!
    Games::SurrenderService.new(game: @game).call
    attributes = @game.reload.attributes
    result = Games::SurrenderService.new(game: @game).call
    assert_not result.success?
    assert_equal "Solo podés responder o rendirte en una partida en curso.", result.error
    assert_equal attributes, @game.reload.attributes
  end
end
