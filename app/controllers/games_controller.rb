class GamesController < PublicController
  before_action :require_player
  before_action :redirect_blocked_player
  before_action :set_game, only: %i[show start answer surrender hint]

  def new
    pending_game = current_player.pending_game
    redirect_to pending_game if pending_game
  end

  def create
    result = Games::AssignService.new(player: current_player, difficulty: params[:difficulty]).call
    if result.success?
      redirect_to result.value, status: :see_other
    else
      @error = result.error
      render :new, status: :unprocessable_entity
    end
  end

  def show
    @server_time = Time.current
  end

  def start
    @game.start!
    redirect_to @game, status: :see_other
  end

  def answer
    result = Games::AnswerService.new(game: @game, answer: params.permit(:answer)[:answer]).call
    if result.success?
      redirect_to result.value, status: :see_other,
        alert: (result.value.in_progress? ? "Respuesta incorrecta. Probá de nuevo." : nil)
    else
      render_game_error(result.error)
    end
  end

  def surrender
    result = Games::SurrenderService.new(game: @game).call
    if result.success?
      redirect_to result.value, status: :see_other
    else
      render_game_error(result.error)
    end
  end

  def hint
    result = Games::RevealHintService.new(game: @game).call
    if result.success?
      redirect_to result.value, status: :see_other
    else
      render_game_error(result.error)
    end
  end

  private

  def render_game_error(error)
    @error = error
    @server_time = Time.current
    render :show, status: :unprocessable_entity
  end

  def set_game
    @game = current_player.games.find(params[:id])
  end
end
