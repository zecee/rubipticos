module Games
  class SurrenderService < BaseService
    def initialize(game:)
      @game = game
    end

    def call
      success(@game.surrender!)
    rescue Game::InvalidTransition => error
      failure(error.message)
    end
  end
end
