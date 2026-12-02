module Games
  class AnswerService < BaseService
    def initialize(game:, answer:)
      @game = game
      @answer = answer
    end

    def call
      success(@game.answer!(answer: @answer))
    rescue Game::InvalidAnswer, Game::InvalidTransition => error
      failure(error.message)
    end
  end
end
