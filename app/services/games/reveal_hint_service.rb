module Games
  class RevealHintService < BaseService
    def initialize(game:)
      @game = game
    end

    def call
      success(@game.reveal_hint!)
    rescue Game::InvalidTransition, Game::HintsExhausted => error
      failure(error.message)
    end
  end
end
