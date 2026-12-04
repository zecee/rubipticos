class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[ new create ]
  layout "admin_auth"
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_session_path, alert: "Demasiados intentos. Probá de nuevo en unos minutos." }

  def new
  end

  def create
    @field_errors = blank_credential_errors
    return render_login_error("Completá los campos marcados en rojo.") if @field_errors.any?

    if inactive_account?
      @field_errors = { email_address: nil }
      render_login_error("Tu usuario está desactivado. Contactá a un administrador.")
    elsif user = User.active.authenticate_by(email_address: params[:email_address].to_s, password: params[:password].to_s)
      start_new_session_for user
      redirect_to after_authentication_url
    else
      # Se marcan los dos campos sin decir cuál falló.
      @field_errors = { email_address: nil, password: nil }
      render_login_error("Email y/o contraseña incorrectos.")
    end
  end

  def destroy
    terminate_session
    redirect_to new_session_path, status: :see_other
  end

  private

  def blank_credential_errors
    { email_address: "Ingresá tu email.", password: "Ingresá tu contraseña." }
      .select { |field, _| params[field].to_s.blank? }
  end

  def render_login_error(message)
    flash.now[:alert] = message
    render :new, status: :unprocessable_entity
  end

  def inactive_account?
    User.where(active: false).exists?(email_address: params[:email_address].to_s.strip.downcase)
  end
end
