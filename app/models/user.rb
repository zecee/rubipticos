class User < ApplicationRecord
  ROLES = %w[admin score_editor].freeze
  ROLE_LABELS = { "admin" => "Administrador", "score_editor" => "Editor de puntajes" }.freeze
  PASSWORD_MIN_LENGTH = 8
  PASSWORD_LENGTH = 12

  has_secure_password
  has_many :sessions, dependent: :destroy

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  validates :email_address, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :password, length: { minimum: PASSWORD_MIN_LENGTH }, allow_nil: true
  validates :role, inclusion: { in: ROLES }
  validate :keeps_an_active_admin, if: :losing_admin_access?

  scope :active, -> { where(active: true) }
  scope :active_admins, -> { active.where(role: "admin") }

  attr_accessor :current_password

  def admin?
    role == "admin"
  end

  def score_editor?
    role == "score_editor"
  end

  def role_label
    ROLE_LABELS.fetch(role)
  end

  def self.generate_password
    SecureRandom.alphanumeric(PASSWORD_LENGTH)
  end

  # Genera una contraseña nueva, cierra las sesiones abiertas y la devuelve en el mensaje
  def reset_password!
    new_password = self.class.generate_password
    transaction do
      update!(password: new_password)
      sessions.destroy_all
    end
    new_password
  end

  # Cambio de contraseña por el propio usuario: exige la actual, valida la nueva
  # y cierra las demás sesiones (la de keep_session sigue abierta).
  def change_password(current_password: nil, password: nil, password_confirmation: nil, keep_session: nil)
    current_ok = current_password.present? && authenticate(current_password.to_s).present?
    self.password = password
    self.password_confirmation = password_confirmation
    valid?

    errors.add(:current_password, current_password.blank? ? :blank : "es incorrecta") unless current_ok
    # has_secure_password ignora un String vacío, por eso se chequea a mano.
    errors.add(:password, :blank) if password.blank?
    errors.add(:password, "debe ser distinta de la actual") if current_ok && password.present? && password == current_password
    return false if errors.any?

    transaction do
      save!(validate: false)
      sessions.where.not(id: keep_session&.id).destroy_all
    end
    true
  end

  private

  # Un administrador activo que deja de serlo, sea porque cambia de rol o porque se desactiva.
  def losing_admin_access?
    persisted? && role_was == "admin" && active_was && !(admin? && active?)
  end

  def keeps_an_active_admin
    return if User.active_admins.where.not(id: id).exists?

    errors.add(:base, "Tiene que quedar al menos un administrador activo.")
  end
end
