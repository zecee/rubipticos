class StreaksController < PublicController
  before_action :require_player
  before_action :redirect_blocked_player

  def show
    @streak = current_player.streak_summary
  end
end
