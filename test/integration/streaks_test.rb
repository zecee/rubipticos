require "test_helper"

class StreaksTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.zone.local(2026, 12, 9, 12)
  end

  teardown do
    travel_back
  end

  test "the English URL requires identification without creating a player" do
    assert_equal "/streak", streak_path

    assert_no_difference "Player.count" do
      get streak_path
    end

    assert_redirected_to new_player_path
  end

  test "new players see zero streaks instructions and a way to play" do
    register_player

    get streak_path

    assert_response :success
    assert_select "title", text: "Mi racha · Rubípticos"
    assert_select "h1", text: "Mi racha."
    assert_select "meta[name=turbo-cache-control][content=no-cache]"
    assert_streaks current: 0, best: 0
    assert_select ".streak-message", text: /Tu primera racha empieza con un críptico/
    assert_select "a[href=?]", new_game_path, text: "Jugar o retomar partida"
    assert_select ".streak-rules", text: /hora de Argentina/
    assert_select "nav a[href=?][aria-current=page]", streak_path, text: "Mi racha"

    get streak_path, headers: { "Turbo-Frame" => "navigation-streak" }
    assert_response :success
    assert_select ".navigation-streak__count", text: "0 días"
  end

  test "the menu includes a lazy frame without querying the player's games during page rendering" do
    register_player
    queries = []
    subscriber = ->(event) { queries << event.payload[:sql] if event.payload[:sql].match?(/FROM "games"/i) }

    ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") do
      get root_path
    end

    assert_response :success
    assert_select "nav a[href=?][data-turbo-frame=_top]", streak_path do
      assert_select "turbo-frame#navigation-streak[loading=lazy][data-src=?]", streak_path
      assert_select "turbo-frame#navigation-streak[src]", count: 0
    end
    assert_empty queries
  end

  test "the navigation frame returns only the current player's active streak" do
    player = register_player
    [ 0, 1, 3, 4, 5 ].each { |days| add_solve(player, days_ago: days) }
    other = Player.create!(name: "Otro jugador")
    8.times { |days| add_solve(other, days_ago: days) }

    get streak_path, params: { player_id: other.id }, headers: { "Turbo-Frame" => "navigation-streak" }

    assert_response :success
    assert_select "turbo-frame#navigation-streak", count: 1 do
      assert_select ".navigation-streak__count", text: "2 días"
    end
    assert_select "#current-streak, #best-streak, header.site-header, footer.site-footer", count: 0
  end

  test "anonymous visitors have no badge and expired identity breaks out of the frame to registration" do
    get root_path
    assert_response :success
    assert_select "turbo-frame#navigation-streak", count: 0

    get streak_path, headers: { "Turbo-Frame" => "navigation-streak" }
    assert_redirected_to new_player_path
    follow_redirect! headers: { "Turbo-Frame" => "navigation-streak" }
    assert_response :success
    assert_select "meta[name=turbo-visit-control][content=reload]"
    assert_select "turbo-frame#navigation-streak", count: 0
  end

  test "the summary belongs to the identified player regardless of parameters" do
    player = register_player
    [ 0, 1, 3, 4, 5 ].each { |days| add_solve(player, days_ago: days) }
    other = Player.create!(name: "Otro jugador")
    8.times { |days| add_solve(other, days_ago: days) }

    get streak_path, params: { player_id: other.id }

    assert_response :success
    assert_streaks current: 2, best: 3
    assert_select ".streak-message", text: /Seguí resolviendo para mantenerla/
  end

  test "a streak stays active when the player last solved yesterday" do
    player = register_player
    [ 1, 2 ].each { |days| add_solve(player, days_ago: days) }

    get streak_path

    assert_response :success
    assert_streaks current: 2, best: 2
  end

  test "expired streaks keep the historical best after a leaderboard reset" do
    player = register_player
    [ 2, 3, 4 ].each { |days| add_solve(player, days_ago: days) }
    AppSetting.instance.reset_leaderboard!

    get streak_path

    assert_response :success
    assert_streaks current: 0, best: 3
    assert_select ".streak-message", text: /Hoy podés empezar una nueva. Tu mejor marca se conserva/
  end

  test "returning after solving shows the new streak" do
    player = register_player
    get streak_path
    assert_streaks current: 0, best: 0
    player.games.create!(cryptic: cryptics(:easy)).start!.answer!(answer: "SECRETO")

    get streak_path

    assert_response :success
    assert_streaks current: 1, best: 1
    assert_select "meta[name=turbo-cache-control][content=no-cache]"
  end

  test "blocked players cannot open their streak page" do
    register_player.block!

    get streak_path

    assert_redirected_to blocked_player_path

    get streak_path, headers: { "Turbo-Frame" => "navigation-streak" }
    assert_redirected_to blocked_player_path
    follow_redirect!
    assert_select "turbo-frame#navigation-streak", count: 0
  end

  test "the streak section is available from every public menu" do
    [ root_path, new_player_path, instructions_path, leaderboard_path ].each do |path|
      get path
      assert_response :success
      assert_select "nav a[href=?]", streak_path, text: "Mi racha"
    end
    register_player
    [ new_game_path, edit_player_path, streak_path ].each do |path|
      get path
      assert_response :success
      assert_select "nav a[href=?]", streak_path, text: "Mi racha"
    end
  end

  private

  def register_player
    post player_path, params: { player: { name: "Jugador" } }
    Player.find_by!(name: "Jugador")
  end

  def assert_streaks(current:, best:)
    assert_select "#current-streak .streak-card__count", text: "#{current} #{current == 1 ? 'día' : 'días'}"
    assert_select "#best-streak .streak-card__count", text: "#{best} #{best == 1 ? 'día' : 'días'}"
  end

  def add_solve(player, days_ago:)
    cryptic = cryptics(:easy).dup
    cryptic.update!(external_id: "streak-page-#{Cryptic.count}")
    finished_at = Time.current - days_ago.days
    player.games.create!(cryptic: cryptic, status: :solved, attempts_count: 1, points: 105,
      started_at: finished_at - 30.seconds, solved_at: finished_at, finished_at: finished_at)
  end
end
