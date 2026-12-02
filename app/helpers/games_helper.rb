module GamesHelper
  def game_clue(game)
    fragments = []
    fragments.concat(Array(game.cryptic.definitions)) if game.hints_used >= 2
    if game.hints_used >= 3
      fragments.concat(Array(game.cryptic.indicators))
      fragments.concat(Array(game.cryptic.material))
    end

    # Escape both inputs so catalog HTML stays text, even inside highlighted fragments.
    clue = ERB::Util.html_escape(game.cryptic.clue)
    phrases = fragments.compact_blank.uniq.sort_by { |fragment| -fragment.length }
      .map { |fragment| ERB::Util.html_escape(fragment) }
    highlight(clue, phrases, sanitize: false)
  end
end
