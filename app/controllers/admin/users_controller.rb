module Admin
  class UsersController < BaseController
    before_action :set_user, only: %i[edit update activate deactivate reset_password]

    def index
      @users = User.order(:email_address)
    end

    def new
      @user = User.new(role: "score_editor")
    end

    def create
      @user = User.new(user_params)
      @user.password = User.generate_password

      if @user.save
        redirect_to admin_users_path, status: :see_other,
                    notice: password_notice(@user, @user.password, "se generó")
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @user.update(user_params)
        redirect_to admin_users_path, status: :see_other, notice: "Usuario #{@user.email_address} actualizado."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def reset_password
      if @user == current_user
        redirect_to admin_users_path, status: :see_other,
                    alert: "No podés restablecer tu propia contraseña desde acá."
      else
        password = @user.reset_password!
        redirect_to admin_users_path, status: :see_other,
                    notice: password_notice(@user, password, "se restableció")
      end
    end

    def activate
      @user.update!(active: true)
      redirect_to admin_users_path, status: :see_other, notice: "Usuario #{@user.email_address} activado."
    end

    def deactivate
      if @user == current_user
        redirect_to admin_users_path, status: :see_other, alert: "No podés desactivar tu propio usuario."
      elsif @user.update(active: false)
        redirect_to admin_users_path, status: :see_other, notice: "Usuario #{@user.email_address} desactivado."
      else
        redirect_to admin_users_path, status: :see_other, alert: @user.errors.full_messages.to_sentence
      end
    end

    private

    def set_user
      @user = User.find(params[:id])
    end

    # La contraseña nunca viene del formulario. Un admin no puede cambiarse el rol a sí mismo.
    def user_params
      permitted = params.expect(user: %i[email_address role])
      permitted.delete(:role) if @user == current_user
      permitted
    end

    # TODO: cuando haya mailer, mandar la contraseña por mail y sacar la aclaración de prueba.
    def password_notice(user, password, action)
      "La contraseña para el usuario '#{user.email_address}' #{action} y se envió a su correo electrónico. " \
        "Aclaración: en esta versión de prueba el correo no se envía y la contraseña es: #{password}"
    end
  end
end
