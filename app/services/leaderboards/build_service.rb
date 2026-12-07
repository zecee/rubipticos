module Leaderboards
  class BuildService
    ORDERINGS = {
      "weekly" => Ordering::Points,
      "historical" => Ordering::Points,
      "streaks" => Ordering::Streaks
    }.freeze
    PERIODS = ORDERINGS.keys.freeze
    LIMIT = 20
    Result = Data.define(:rows, :current_player_row, :period, :difficulty, :since, :reset_at)

    def initialize(period: "weekly", difficulty: nil, player: nil, now: Time.current)
      @period = PERIODS.include?(period) ? period : "weekly"
      @difficulty = difficulty if @period != "streaks" && Cryptic::DIFFICULTIES.include?(difficulty)
      @player = player
      @now = now.in_time_zone
    end

    def call
      @reset_at = AppSetting.instance.leaderboard_reset_at
      @since = [ @reset_at, (@now.beginning_of_week(:monday) if @period == "weekly") ].compact.max
      rows = ranked_rows
      Result.new(
        rows: rows.first(LIMIT),
        current_player_row: rows.find { |row| row.position > LIMIT && row.player_id == @player&.id },
        period: @period, difficulty: @difficulty, since: @since, reset_at: @reset_at
      )
    end

    private

    def build_rows
      players = Player.unblocked.select(:id, :name).to_a
      games = filtered_games.group_by(&:player_id)
      streaks = Player.streaks_for(player_ids: players.map(&:id), now: @now)
      players.map do |player|
        Row.from_player(player, games: games.fetch(player.id, []), streak: streaks.fetch(player.id))
      end
    end

    def filtered_games
      Game.solved.resolved_since(@since).resolved_until(@now).with_difficulty(@difficulty)
        .where(player_id: Player.unblocked.select(:id))
        .select(:player_id, :points, :started_at, :solved_at, :hints_used).to_a
    end

    def ranked_rows
      ordering = ORDERINGS.fetch(@period).new
      ordered = build_rows.sort_by { |row| ordering.key(row) }
      ordered.each_with_index.map { |row, index| row.with(position: index + 1) }
    end
  end
end
