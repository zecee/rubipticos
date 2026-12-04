module Admin
  # Base de todo el backend. Por defecto cada acción exige rol administrador:
  # un controlador que también admite al editor de puntajes lo declara con
  # `allow_score_editors`. Así, una sección nueva nace cerrada.
  class BaseController < ApplicationController
    layout "admin"

    before_action :require_active_user
    before_action :require_admin

    helper_method :current_user

    def self.allow_score_editors(**options)
      skip_before_action :require_admin, **options
    end

    private

    def current_user
      Current.user
    end

    def require_active_user
      return if current_user&.active?

      terminate_session
<<<<<<< HEAD
      redirect_to new_session_path, alert: "Tu usuario está desactivado. Contactá a un administrador."
=======
      redirect_to new_session_path, alert: "Tu usuario está desactivado."
>>>>>>> main
    end

    def require_admin
      return if current_user.admin?

      render "admin/shared/forbidden", status: :forbidden
    end

    # will_paginate falla con páginas que no son números positivos; en ese caso, la primera.
    def current_page
      page = params[:page].to_s
      page.match?(/\A[1-9]\d*\z/) ? page.to_i : 1
    end
  end
end
