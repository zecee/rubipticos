class Game < ApplicationRecord
  MAX_ATTEMPTS = 5
  MAX_HINTS = 4
  MINIMUM_POINTS = 10

  class InvalidTransition < StandardError; end
  class InvalidAnswer < StandardError; end
  class HintsExhausted < StandardError; end

  belongs_to :player
  belongs_to :cryptic

  enum :status, {
    prepared: "PREPARED",
    in_progress: "IN_PROGRESS",
    solved: "SOLVED",
    surrendered: "SURRENDERED",
    failed: "FAILED"
  }, validate: true

  scope :pending, -> { where(status: %i[prepared in_progress]) }
  scope :resolved_since, ->(time) { where(solved_at: time..) if time.present? }
  scope :resolved_until, ->(time) { where(solved_at: ..time) if time.present? }
  scope :with_difficulty, lambda { |difficulty|
    joins(:cryptic).merge(Cryptic.with_difficulty(difficulty)) if difficulty.present?
  }

  validates :cryptic_id, uniqueness: { scope: :player_id }
  validates :player_id, uniqueness: { conditions: -> { pending } }, if: -> { prepared? || in_progress? }
  validates :attempts_count, numericality: { only_integer: true, in: 0..MAX_ATTEMPTS }
  validates :hints_used, numericality: { only_integer: true, in: 0..MAX_HINTS }
  validates :hints_used, numericality: { equal_to: 0 }, if: :prepared?
  validates :points, numericality: {
    only_integer: true, greater_than_or_equal_to: MINIMUM_POINTS
  }, if: :solved?
  validates :points, numericality: { only_integer: true, equal_to: 0 }, unless: :solved?
  validates :started_at, absence: true, if: :prepared?
  validates :started_at, presence: true, unless: :prepared?
  validates :finished_at, presence: true, if: :finished?
  validates :finished_at, absence: true, unless: :finished?
  validates :solved_at, presence: true, if: :solved?
  validates :solved_at, absence: true, unless: :solved?
  validate :consistent_timestamps
  validate :attempts_match_status

  def finished?
    solved? || surrendered? || failed?
  end

  def attempts_remaining
    MAX_ATTEMPTS - attempts_count
  end

  def hints_available?
    in_progress? && hints_used < MAX_HINTS
  end

  def reveal_hint!
    with_lock do
      if !in_progress?
        raise InvalidTransition, "Solo podés pedir pistas en una partida en curso."
      end
      raise HintsExhausted, "Ya pediste las cuatro pistas de esta partida." if hints_used == MAX_HINTS

      update!(hints_used: hints_used + 1)
    end
    self
  end

  def start!
    with_lock do
      update!(status: :in_progress, started_at: Time.current) if prepared?
    end
    self
  end

  def elapsed_seconds
    return 0 if started_at.nil?

    end_time = finished_at || Time.current
    seconds = (end_time - started_at).to_i

    [ seconds, 0 ].max
  end

  def answer!(answer:)
    with_lock do
      require_in_progress!
      normalized = Cryptic.letters(answer)
      raise InvalidAnswer, "Escribí una respuesta con letras. No se consumió ningún intento." if normalized.empty?

      self.attempts_count += 1

      if normalized == Cryptic.letters(cryptic.answer)
        finish!(status: :solved)
      elsif attempts_remaining.zero?
        finish!(status: :failed)
      else
        save!
      end
    end
    self
  end

  def surrender!
    with_lock do
      require_in_progress!
      finish!(status: :surrendered)
    end
    self
  end

  private

  def require_in_progress!
    raise InvalidTransition, "Solo podés responder o rendirte en una partida en curso." unless in_progress?
  end

  def finish!(status:)
    self.status = status
    self.finished_at = Time.current
    self.solved_at = finished_at if solved?
    self.points = solved? ? calculate_points : 0
    save!
  end

  def calculate_points
    # A player may have a preloaded history from before this game's resolution.
    player.solved_games.reset
    Scoring::Calculate.new(
      cryptic: cryptic,
      elapsed_seconds: elapsed_seconds,
      hints_used: hints_used,
      streak_days: player.current_streak(today: solved_at.in_time_zone.to_date, include_today: true)
    ).call
  end

  def consistent_timestamps
    if finished_at && started_at && finished_at < started_at
      errors.add(:finished_at, "no puede ser anterior al inicio")
    end
    if solved? && solved_at != finished_at
      errors.add(:solved_at, "debe coincidir con el fin")
    end
  end

  def attempts_match_status
    return unless attempts_count.is_a?(Integer)

    valid_attempts =
      case status
      when "prepared"
        attempts_count.zero?
      when "in_progress"
        (0...MAX_ATTEMPTS).cover?(attempts_count)
      when "solved"
        (1..MAX_ATTEMPTS).cover?(attempts_count)
      when "failed"
        attempts_count == MAX_ATTEMPTS
      else
        true
      end

    if !valid_attempts
      errors.add(:attempts_count, "no coincide con el estado de la partida")
    end
  end
end
