module Admin
  class ErrorsController < BaseController
    allow_score_editors

    def not_found
      render "admin/shared/not_found", status: :not_found
    end
  end
end
