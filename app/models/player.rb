require "digest"

class Player < ApplicationRecord
  NAME_LENGTH = 3..20
  StreakStats = Data.define(:current, :best)

  has_many :games, dependent: :restrict_with_exception
  has_many :solved_games, -> { where.not(solved_at: nil) }, class_name: "Game", inverse_of: :player

  scope :blocked, -> { where.not(blocked_at: nil) }
  scope :unblocked, -> { where(blocked_at: nil) }

  # Ordena por puntaje (mismo criterio que total_points) de mayor a menor; empata por nombre.
  scope :ranked, lambda { |since: nil|
    solved = Game.where.not(solved_at: nil).where(Game.arel_table[:player_id].eq(arel_table[:id]))
    solved = solved.where(solved_at: since..) if since
    score = Arel.sql("(#{solved.select('COALESCE(SUM(games.points), 0)').to_sql})")
    order(score.desc, :name_key)
  }

  attr_reader :identity_token

  normalizes :name, with: ->(name) { name.gsub(/\A\p{Space}+|\p{Space}+\z/, "") }

  before_validation :set_name_key
  before_validation :generate_identity_token, on: :create

  validates :name, presence: true, length: { in: NAME_LENGTH }
  validates :name_key, presence: true, uniqueness: true
  validates :token_digest, presence: true, length: { is: 64 }

  def self.from_identity_token(token)
    return unless token.is_a?(String) && token.match?(/\A[A-Za-z0-9_-]{43}\z/)

    find_by(token_digest: Digest::SHA256.hexdigest(token))
  end

  def save_with_name_conflict
    save
  rescue ActiveRecord::RecordNotUnique
    raise unless self.class.where(name_key: name_key).where.not(id: id).exists?

    errors.add(:name_key, :taken)
    false
  end

  def blocked?
    blocked_at.present?
  end

  # Bloquea un nombre ofensivo: el jugador deja de aparecer en la tabla de posiciones.
  def block!
    update!(blocked_at: Time.current) unless blocked?
  end

  def unblock!
    update!(blocked_at: nil)
  end

  # Días consecutivos con al menos un críptico resuelto, terminando hoy o ayer.
  # Si ayer no resolvió nada y hoy todavía tampoco, la racha se perdió.
  def current_streak(today: Time.zone.today, include_today: false)
    streak_summary(today: today, include_today: include_today).current
  end

  def best_streak(today: Time.zone.today)
    streak_summary(today: today).best
  end

  def streak_summary(today: Time.zone.today, include_today: false)
    dates = solved_dates
    dates << today if include_today
    self.class.streak_stats(dates: dates, today: today)
  end

  # Shared by an individual player's streak and batched leaderboard histories.
  def self.streak_stats(dates:, today: Time.zone.today)
    days = dates.select { |date| date <= today }.uniq.sort
    streaks = days.slice_when { |previous, current| current != previous.next_day }.to_a
    latest_streak = streaks.last || []
    active = latest_streak.last.in?([ today, today.yesterday ])

    StreakStats.new(
      current: active ? latest_streak.size : 0,
      best: streaks.map(&:size).max || 0
    )
  end

  def self.streaks_for(player_ids:, now: Time.current)
    now = now.in_time_zone
    dates_by_player = Game.solved.resolved_until(now).where(player_id: player_ids)
      .pluck(:player_id, :solved_at)
      .group_by(&:first)
      .transform_values do |resolutions|
        resolutions.map { |_, solved_at| solved_at.in_time_zone.to_date }
      end

    player_ids.index_with do |player_id|
      streak_stats(dates: dates_by_player.fetch(player_id, []), today: now.to_date)
    end
  end

  def total_points(since: nil)
    games = solved_games.to_a
    games = games.select { |game| game.solved_at >= since } if since
    games.sum(&:points)
  end

  def pending_game
    games.pending.first
  end

  def name_suggestion
    suffix_number = 2
    loop do
      suffix = "_#{suffix_number}"
      candidate = "#{name.to_s.first(NAME_LENGTH.max - suffix.length)}#{suffix}"
      return candidate unless self.class.exists?(name_key: candidate.downcase(:fold))

      suffix_number += 1
    end
  end

  private

  def solved_dates
    solved_games.pluck(:solved_at).map { |solved_at| solved_at.in_time_zone.to_date }
  end

  def set_name_key
    self.name_key = name&.downcase(:fold)
  end

  def generate_identity_token
    return if token_digest.present?

    @identity_token = SecureRandom.urlsafe_base64(32)
    self.token_digest = Digest::SHA256.hexdigest(identity_token)
  end
end
