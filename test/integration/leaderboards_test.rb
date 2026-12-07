require "test_helper"

class LeaderboardsTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.zone.local(2026, 12, 9, 12)
  end

  teardown do
    travel_back
  end

  test "leaderboard has an English URL and is public with three tabs" do
    assert_equal "/leaderboard", leaderboard_path
    get leaderboard_path

    assert_response :success
    assert_predicate cookies[:player_token], :blank?
    assert_select "h1", text: "Tabla de posiciones."
    assert_select "turbo-frame#leaderboard[data-turbo-action=advance]", count: 1
    assert_select ".leaderboard-tabs a", count: 3
    assert_select ".leaderboard-tabs a[aria-current=page]", text: "Esta semana"
    assert_select "nav.site-nav a[href=?][aria-current=page]", leaderboard_path
    assert_select "header.site-header", count: 1
    assert_select "footer.site-footer", count: 1
    assert_select ".leaderboard-empty", text: /Todavía no hay jugadores/
    assert_select "turbo-frame#leaderboard a[href=?][data-turbo-frame=_top]", new_game_path
  end

  test "frame requests update tabs filters and results together" do
    easy_player = Player.create!(name: "Facil")
    medium_player = Player.create!(name: "Medio")
    add_solve(easy_player, points: 150)
    add_solve(medium_player, points: 200, cryptic: cryptics(:medium))

    get leaderboard_path(period: "historical", difficulty: "facil"), headers: { "Turbo-Frame" => "leaderboard" }

    assert_response :success
    assert_select "header.site-header, footer.site-footer, link[rel=stylesheet], script[type=importmap]", count: 0
    assert_select "turbo-frame#leaderboard[data-turbo-action=advance]", count: 1 do
      assert_select ".leaderboard-tabs a[aria-current=page]", text: "Histórico"
      assert_select "form[method=get][data-controller=auto-submit][data-action='change->auto-submit#submit']" do
        assert_select "input[type=hidden][name=period][value=historical]"
        assert_select "input[type=radio][name=difficulty][value=facil][checked]"
        assert_select "#difficulty-selection", text: "Fácil"
        assert_select "input[type=submit], button[type=submit]", count: 0
      end
      assert_select "#leaderboard-player-#{easy_player.id} .leaderboard-points", text: "150"
      assert_select "#leaderboard-player-#{medium_player.id} .leaderboard-points", text: "0"
      assert_select "a[href=?]", leaderboard_path(period: "weekly", difficulty: "facil")
    end

    get leaderboard_path(period: "streaks"), headers: { "Turbo-Frame" => "leaderboard" }

    assert_response :success
    assert_select "turbo-frame#leaderboard" do
      assert_select ".leaderboard-tabs a[aria-current=page]", text: "Mejores rachas"
      assert_select "form.leaderboard-filters", count: 0
      assert_select "#leaderboard-order", text: /Orden por racha activa/
      assert_select "#leaderboard-player-#{medium_player.id} .leaderboard-points", text: "200"
    end
  end

  test "a blocked player can still read the leaderboard, even inside the frame, without a row of their own" do
    post player_path, params: { player: { name: "Jugador" } }
    blocked = Player.find_by!(name: "Jugador")
    blocked.block!

    get leaderboard_path, headers: { "Turbo-Frame" => "leaderboard" }

    assert_response :success
    assert_select "turbo-frame#leaderboard"
    assert_select ".leaderboard-current-player", count: 0
    assert_select "#leaderboard-player-#{blocked.id}", count: 0
  end

  test "the public menu links to the leaderboard before and after identification" do
    [ root_path, new_player_path, instructions_path ].each do |path|
      get path
      assert_select "nav a[href=?]", leaderboard_path, text: "Tabla de posiciones"
    end
    post player_path, params: { player: { name: "Jugador" } }
    get new_game_path
    assert_select "nav a[href=?]", leaderboard_path
    get edit_player_path
    assert_select "nav a[href=?]", leaderboard_path
  end

  test "a real solved game appears with saved points and the current player is highlighted" do
    post player_path, params: { player: { name: "Jugador" } }
    post games_path, params: { difficulty: "facil" }
    game = Game.last
    post start_game_path(game)
    post answer_game_path(game), params: { answer: game.cryptic.answer }

    get leaderboard_path(period: "historical", difficulty: "facil")

    assert_response :success
    assert_select ".leaderboard-table thead th", count: 8
    assert_select "tr#leaderboard-player-#{game.player_id}.leaderboard-current-player" do
      assert_select ".leaderboard-position", text: "1"
      assert_select ".leaderboard-name", text: "Jugador Vos"
      assert_select ".leaderboard-points", text: "105"
      assert_select ".streak-badge", text: "1 día"
    end
    assert_select "tfoot", count: 0
    assert_select "input[type=radio][name=difficulty][value=facil][checked]"
  end

  test "a player outside the top twenty sees their own position at the foot" do
    21.times do |index|
      add_solve(Player.create!(name: "Top #{index}"), points: 200)
    end
    post player_path, params: { player: { name: "Mi jugador" } }
    player = Player.find_by!(name: "Mi jugador")
    add_solve(player, points: 100)

    get leaderboard_path

    assert_select ".leaderboard-table tbody tr", count: 20
    assert_select "tfoot tr.leaderboard-current-player", count: 1 do
      assert_select ".leaderboard-position", text: "22"
      assert_select ".leaderboard-points", text: "100"
    end
  end

  test "streaks tab ignores difficulty and invalid filters use defaults" do
    get leaderboard_path(period: "streaks", difficulty: "facil")
    assert_response :success
    assert_select ".leaderboard-tabs a[aria-current=page]", text: "Mejores rachas"
    assert_select "form.leaderboard-filters", count: 0

    get leaderboard_path(period: "invalid", difficulty: "invalid")
    assert_response :success
    assert_select ".leaderboard-tabs a[aria-current=page]", text: "Esta semana"
    assert_select "input[type=radio][name=difficulty][value=''][checked]"
    assert_select "#difficulty-selection", text: "Todas"
  end

  test "blocked players are absent and names are escaped" do
    blocked = Player.create!(name: "Bloqueado")
    add_solve(blocked)
    blocked.block!
    add_solve(Player.create!(name: "<script>x</script>"))

    get leaderboard_path

    assert_select "tr#leaderboard-player-#{blocked.id}", count: 0
    assert_select ".leaderboard-name", text: "<script>x</script>"
    assert_select ".leaderboard-table script", count: 0
  end

  test "resetting the leaderboard removes old totals without changing streaks or saved points" do
    post player_path, params: { player: { name: "Jugador" } }
    game = add_solve(Player.find_by!(name: "Jugador"), points: 150)
    sign_in_as users(:one)
    travel 1.second
    post reset_leaderboard_admin_players_path

    get leaderboard_path(period: "historical")

    assert_select ".leaderboard-current-player" do
      assert_select ".leaderboard-points", text: "0"
      assert_select ".streak-badge", text: "1 día"
    end
    assert_select "#leaderboard-order", text: /último reinicio/
    assert_equal 150, game.reload.points
  end

  private

  def add_solve(player, points: 100, cryptic: cryptics(:easy))
    player.games.create!(cryptic: cryptic, status: :solved, attempts_count: 1, points: points,
      started_at: Time.current - 60.seconds, solved_at: Time.current, finished_at: Time.current)
  end
end
