module Admin
  class CrypticsController < BaseController
    PER_PAGE = 10

    before_action :set_cryptic, only: %i[show update]

    def index
      @q = Cryptic.ransack(search_params)
      @sources = Cryptic.sources

      @cryptics = @q.result
                     .order(:external_id)
                     .paginate(page: current_page, per_page: PER_PAGE)
    end

    def show
      @stats = @cryptic.play_stats
    end

    def update
      active = params.expect(cryptic: [ :active ]).fetch(:active)
      @cryptic.change_activation!(ActiveModel::Type::Boolean.new.cast(active))
      @stats = @cryptic.play_stats

      respond_to do |format|
        format.turbo_stream
        format.html { redirect_to admin_cryptic_path(@cryptic), status: :see_other }
      end
    end

    private

    def set_cryptic
      @cryptic = Cryptic.find(params[:id])
    end

    def search_params
      params.fetch(:q, {}).permit(
        :difficulty_eq,
        :puzzle_type_eq,
        :active_eq,
        :source_eq
      )
    end
  end
end
