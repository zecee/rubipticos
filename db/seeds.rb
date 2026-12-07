# Primer administrador del backend
admin = User.find_or_create_by!(email_address: "admin@rubipticos.test") do |user|
  user.password = ENV.fetch("ADMIN_PASSWORD", "password")
  user.role = "admin"
end
puts "Admin: #{admin.email_address}"

# Reglas de puntaje iniciales: 100 puntos por tipo y multiplicadores 1, 2 y 3.
# Si ya existen no se tocan, para no pisar lo que se haya editado en el panel.
Cryptic::PUZZLE_TYPES.each do |puzzle_type|
  PuzzleTypeScore.find_or_create_by!(puzzle_type: puzzle_type) { |score| score.points = PuzzleTypeScore::DEFAULT_POINTS }
end
DifficultyMultiplier::DEFAULTS.each do |difficulty, multiplier|
  DifficultyMultiplier.find_or_create_by!(difficulty: difficulty) { |rule| rule.multiplier = multiplier }
end
puts "Reglas de puntaje: #{PuzzleTypeScore.count} tipos, #{DifficultyMultiplier.count} dificultades."

SOURCE_URL = "https://ecorrons.github.io/cryptics-api/v1/cryptics.json"
setting = AppSetting.instance

begin
  run = Cryptics::Sync.new(source_url: setting.source_url).call
  puts "Catálogo (#{run.status_label}): #{run.created_count} creados, " \
       "#{run.updated_count} actualizados, #{run.deactivated_count} desactivados, " \
       "#{run.rejected_count} rechazados."
  run.rejections.each { |r| puts "  - #{r['id']}: #{r['reason']}" }
rescue Cryptics::Sync::Error => e
  warn "No se pudo cargar el catálogo: #{e.message}"
  warn "Verificá la conexión e intentalo de nuevo."
end

# Crípticos de ejemplo para probar el backend con casos que el catálogo de la cátedra no trae
# (solo en desarrollo): otro origen, sin autor ni ayudas, respuesta de dos palabras e inactivo.
# Como no vienen en la fuente, la próxima sincronización los desactiva.
if Rails.env.development?
  [
    { external_id: "demo-001", clue: "Felino o herramienta para cambiar la rueda", answer: "GATO",
      definitions: [ "Felino", "herramienta para cambiar la rueda" ], puzzle_type: "doble_definicion",
      difficulty: "facil", source: "Demo local", active: true },
    { external_id: "demo-002", clue: "Pareja ideal o mitad de una fruta", answer: "MEDIA NARANJA",
      definitions: [ "Pareja ideal", "mitad de una fruta" ], puzzle_type: "doble_definicion",
      difficulty: "medio", source: "Demo local", author: "Equipo", hint: "Se dice de la pareja perfecta.",
      active: false }
  ].each do |attributes|
    Cryptic.find_or_create_by!(external_id: attributes[:external_id]) { |cryptic| cryptic.assign_attributes(attributes) }
  end
end

# Partidas de ejemplo para ver las estadísticas de los crípticos en el backend (solo en desarrollo).
# Cada partida usa su propio jugador porque un jugador no puede tener dos partidas abiertas a la vez.
if Rails.env.development? && !Player.exists?(name: "Demo 01")
  # external_id => [segundos hasta resolver, o nil si no lo resolvió (o :prepared si no arrancó)]
  demo_games = {
    "cr-001" => [ 20, 35, 48, 77 ],             # 100 % resuelto, menos de un minuto
    "cr-002" => [ 95, 140, 210, nil, nil ],      # 60 % resuelto, minutos
    "cr-003" => [ nil, nil, nil ],               # jugado y nunca resuelto
    "cr-004" => [ 3_725 ],                       # más de una hora
    "cr-005" => [ :prepared ]                    # asignado pero sin arrancar: no cuenta como jugado
  }
  cryptics = Cryptic.where(external_id: demo_games.keys).index_by(&:external_id)
  started_at = 3.days.ago.change(usec: 0)
  rows = demo_games.flat_map do |external_id, outcomes|
    cryptic = cryptics[external_id] or next []
    outcomes.map { |outcome| [ cryptic, outcome ] }
  end

  rows.each.with_index(1) do |(cryptic, outcome), index|
    player = Player.create!(name: format("Demo %02d", index))
    game = { player_id: player.id, cryptic_id: cryptic.id, created_at: started_at, updated_at: started_at }
    game.merge!(
      if outcome == :prepared
        { status: "PREPARED" }
      elsif outcome.nil?
        { status: "IN_PROGRESS", started_at: started_at }
      else
        finished_at = started_at + outcome.seconds
        points = Scoring::Calculate.new(
          cryptic: cryptic, elapsed_seconds: outcome, hints_used: 0, streak_days: 1
        ).call
        { status: "SOLVED", started_at: started_at, solved_at: finished_at, finished_at: finished_at,
          attempts_count: 1, points: points }
      end
    )
    Game.create!(game)
  end
  puts "Partidas de ejemplo: #{rows.size}."
end

# Jugadores de demo con historial en las tres dificultades (solo en desarrollo), para mostrar
# la tabla de posiciones semanal e histórica, las rachas y las partidas resueltas, rendidas,
# falladas y en curso. Las fechas son relativas al momento de correr db:seed.
if Rails.env.development? && !Player.exists?(name_key: "lucia")
  # [dificultad, hace cuántos días, estado, segundos jugados, pistas, intentos]
  demo_histories = {
    "Lucía" => [
      [ "facil", 30, :solved, 45, 0, 1 ], [ "medio", 25, :solved, 170, 0, 1 ],
      [ "avanzado", 6, :solved, 260, 0, 2 ], [ "facil", 5, :solved, 38, 0, 1 ],
      [ "medio", 4, :solved, 150, 1, 1 ], [ "avanzado", 3, :failed, 640, 2, 5 ],
      [ "facil", 3, :solved, 62, 0, 1 ], [ "facil", 2, :solved, 25, 0, 1 ],
      [ "avanzado", 1, :solved, 410, 1, 3 ], [ "medio", 0, :solved, 120, 0, 1 ]
    ],
    "Martín" => [
      [ "medio", 20, :solved, 240, 1, 2 ], [ "facil", 19, :solved, 70, 0, 1 ],
      [ "avanzado", 18, :surrendered, 900, 3, 3 ], [ "medio", 10, :solved, 600, 2, 4 ],
      [ "facil", 2, :solved, 55, 0, 2 ], [ "avanzado", 1, :solved, 1_500, 2, 2 ],
      [ "medio", 1, :failed, 380, 1, 5 ]
    ],
    "Sofía" => [
      [ "facil", 8, :solved, 95, 1, 2 ], [ "facil", 7, :solved, 130, 2, 3 ],
      [ "medio", 7, :surrendered, 420, 2, 1 ], [ "facil", 1, :solved, 50, 0, 1 ],
      [ "facil", 0, :solved, 3_800, 0, 2 ], [ "avanzado", 0, :in_progress, 300, 1, 2 ]
    ],
    "Tomás" => [
      [ "avanzado", 12, :solved, 290, 0, 1 ], [ "avanzado", 11, :solved, 720, 1, 2 ],
      [ "medio", 3, :solved, 90, 0, 1 ], [ "facil", 3, :surrendered, 200, 4, 2 ]
    ]
  }

  # Cada jugador necesita crípticos distintos: si el catálogo no cargó, no se crea nada a medias.
  needed = demo_histories.values.map { |history| history.map(&:first).tally }
                         .reduce { |total, counts| total.merge(counts) { |_, a, b| [ a, b ].max } }
  available = Cryptic.active.group(:difficulty).count
  missing = needed.select { |difficulty, count| available.fetch(difficulty, 0) < count }.keys

  if missing.any?
    warn "Jugadores de demo: faltan crípticos activos (#{missing.join(', ')}). " \
         "Cargá el catálogo y volvé a correr db:seed."
  else
    ActiveRecord::Base.transaction do
      demo_histories.each do |name, history|
        player = Player.create!(name: name)
        used_cryptic_ids = []

        history.each.with_index(1) do |(difficulty, days_ago, status, seconds, hints, attempts), index|
          candidates = Cryptic.active.with_difficulty(difficulty).where.not(id: used_cryptic_ids).order(:external_id)
          cryptic = candidates.offset(player.id % 3).first || candidates.first
          used_cryptic_ids << cryptic.id

          # La partida en curso arrancó hace un rato; las terminadas, el día indicado.
          ended_at = status == :in_progress ? Time.current : days_ago.days.ago - (index * 17).minutes
          ended_at = ended_at.change(usec: 0)
          started_at = ended_at - seconds.seconds
          game = { player: player, cryptic: cryptic, status: status, started_at: started_at,
                   hints_used: hints, attempts_count: attempts, created_at: started_at, updated_at: ended_at }

          unless status == :in_progress
            game[:finished_at] = ended_at
            if status == :solved
              player.solved_games.reset
              streak = player.current_streak(today: ended_at.to_date, include_today: true)
              game[:solved_at] = ended_at
              game[:points] = Scoring::Calculate.new(
                cryptic: cryptic, elapsed_seconds: seconds, hints_used: hints, streak_days: streak
              ).call
            end
          end

          Game.create!(game)
        end
      end
    end
    puts "Jugadores de demo: #{demo_histories.keys.to_sentence} " \
         "(#{Game.joins(:player).where(players: { name: demo_histories.keys }).count} partidas)."
  end
end
