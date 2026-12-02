require "test_helper"

class Games::RevealHintServiceTest < ActiveSupport::TestCase
  setup do
    @game = Player.create!(name: "Jugador").games.create!(cryptic: cryptics(:easy))
  end

  test "returns the game with the next hint unlocked" do
    @game.start!
    result = Games::RevealHintService.new(game: @game).call
    assert_predicate result, :success?
    assert_equal @game, result.value
    assert_nil result.error
    assert_equal 1, @game.reload.hints_used
  end

  test "returns errors for invalid state and exhausted hints" do
    result = Games::RevealHintService.new(game: @game).call
    assert_not result.success?
    assert_nil result.value
    assert_equal "Solo podés pedir pistas en una partida en curso.", result.error
    assert_equal 0, @game.reload.hints_used

    @game.start!
    4.times { @game.reveal_hint! }
    result = Games::RevealHintService.new(game: @game).call
    assert_not result.success?
    assert_equal "Ya pediste las cuatro pistas de esta partida.", result.error
    assert_equal 4, @game.reload.hints_used
  end
end
