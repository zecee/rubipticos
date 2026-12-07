module Leaderboards
  Row = Data.define(:position, :player_id, :name, :points, :solved_count, :average_seconds,
    :unhinted_percentage, :current_streak, :best_streak) do
    def self.from_player(player, games:, streak:)
      statistics = Statistics.new(games: games)
      new(
        position: nil, player_id: player.id, name: player.name,
        points: statistics.points, solved_count: statistics.solved_count,
        average_seconds: statistics.average_seconds, unhinted_percentage: statistics.unhinted_percentage,
        current_streak: streak.current, best_streak: streak.best
      )
    end
  end
end
