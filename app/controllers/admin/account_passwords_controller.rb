module Admin
  # Cada usuario cambia su propia contraseña; sirve para cualquier rol.
  class AccountPasswordsController < BaseController
    allow_score_editors

    def edit
      @user = current_user
    end

    def update
      @user = current_user
      if @user.change_password(**password_params, keep_session: Current.session)
        redirect_to admin_root_path, status: :see_other, notice: "Tu contraseña se cambió correctamente."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    private

    def password_params
      params.expect(user: %i[current_password password password_confirmation]).to_h.symbolize_keys
    end
  end
end
