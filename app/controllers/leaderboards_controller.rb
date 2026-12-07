class LeaderboardsController < PublicController
  layout :leaderboard_layout

  def show
    filters = params.permit(:period, :difficulty).to_h.symbolize_keys
    @leaderboard = Leaderboards::BuildService.new(**filters, player: current_player).call
  end

  private

  def leaderboard_layout
    turbo_frame_request? ? "turbo_rails/frame" : "public"
  end
end
