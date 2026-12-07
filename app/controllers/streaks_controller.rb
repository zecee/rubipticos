class StreaksController < PublicController
  before_action :require_player

  def show
    @streak = current_player.streak_summary
  end
end
