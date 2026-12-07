module LeaderboardsHelper
  def leaderboard_time(seconds)
    return "—" if seconds.nil?

    total = seconds.round
    hours, rest = total.divmod(3600)
    minutes, seconds = rest.divmod(60)
    hours.positive? ? format("%d:%02d:%02d", hours, minutes, seconds) : format("%d:%02d", minutes, seconds)
  end

  def leaderboard_percentage(value)
    value.nil? ? "—" : number_to_percentage(value, precision: 0, format: "%n %")
  end

  def leaderboard_streak_badge(days)
    return "—" if days.zero?

    tag.span(pluralize(days, "día", plural: "días"), class: "streak-badge", title: "Mejor racha histórica")
  end
end
