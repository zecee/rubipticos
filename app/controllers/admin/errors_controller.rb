module Admin
  class ErrorsController < BaseController
    allow_score_editors

    def not_found
      respond_to do |format|
        format.html { render "admin/shared/not_found", status: :not_found }
        format.any { head :not_found }
      end
    end
  end
end
