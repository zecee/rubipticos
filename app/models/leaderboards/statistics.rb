module Leaderboards
  class Statistics
    def initialize(games:)
      @games = games
    end

    def points
      @games.sum(&:points)
    end

    def solved_count
      @games.size
    end

    def average_seconds
      return if @games.empty?

      @games.sum { |game| game.solved_at - game.started_at } / solved_count.to_f
    end

    def unhinted_percentage
      return if @games.empty?

      100.0 * @games.count { |game| game.hints_used.zero? } / solved_count
    end
  end
end
