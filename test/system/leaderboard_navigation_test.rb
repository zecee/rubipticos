require "application_system_test_case"

class LeaderboardNavigationTest < ApplicationSystemTestCase
  test "shows a loader during the frame request and hides it when the new results arrive" do
    medium = Player.create!(name: "Medio")
    add_solve(medium, cryptic: cryptics(:medium), points: 200)
    visit leaderboard_path
    assert_no_selector ".leaderboard-loading"

    page.driver.browser.execute_cdp("Network.enable")
    page.driver.browser.execute_cdp("Network.emulateNetworkConditions",
      offline: false, latency: 1000, downloadThroughput: -1, uploadThroughput: -1)

    select "Fácil", from: "Dificultad"

    assert_selector "turbo-frame#leaderboard[busy] .leaderboard-loading[role=status]", text: "Cargando resultados…"
    assert_selector "#leaderboard-player-#{medium.id} .leaderboard-points", text: "0", exact_text: true
    assert_no_selector ".leaderboard-loading"
  end

  test "difficulty and tabs update the frame preserve the header and support browser back" do
    easy = Player.create!(name: "Facil")
    medium = Player.create!(name: "Medio")
    add_solve(easy, cryptic: cryptics(:easy), points: 150)
    add_solve(medium, cryptic: cryptics(:medium), points: 200)

    visit leaderboard_path
    assert_selector "turbo-frame#leaderboard .leaderboard-tabs a[aria-current=page]", text: "Esta semana"
    page.execute_script("window.leaderboardHeader = document.querySelector('.site-header')")
    page.execute_script(<<~JS)
      document.addEventListener("turbo:load", event => {
        const url = new URL(event.detail.url)
        document.documentElement.dataset.rankingPeriod = url.searchParams.get("period") || "weekly"
        document.documentElement.dataset.rankingDifficulty = url.searchParams.get("difficulty") || ""
      })
    JS

    select "Fácil", from: "Dificultad"

    assert_selector "#leaderboard-player-#{medium.id} .leaderboard-points", text: "0", exact_text: true
    assert_no_selector "turbo-frame#leaderboard[busy]"
    assert_completed_visit period: "weekly", difficulty: "facil"
    assert_filters "period" => "weekly", "difficulty" => "facil"
    assert page.evaluate_script("window.leaderboardHeader === document.querySelector('.site-header')")

    within ".leaderboard-tabs" do
      click_link "Histórico"
    end
    assert_selector ".leaderboard-tabs a[aria-current=page]", text: "Histórico"
    assert_no_selector "turbo-frame#leaderboard[busy]"
    assert_completed_visit period: "historical", difficulty: "facil"
    assert_filters "period" => "historical", "difficulty" => "facil"
    assert page.evaluate_script("window.leaderboardHeader === document.querySelector('.site-header')")

    within ".leaderboard-tabs" do
      click_link "Mejores rachas"
    end
    assert_selector ".leaderboard-tabs a[aria-current=page]", text: "Mejores rachas"
    assert_no_selector "turbo-frame#leaderboard[busy]"
    assert_completed_visit period: "streaks"
    assert_no_selector "form.leaderboard-filters"
    assert_filters "period" => "streaks"
    assert page.evaluate_script("window.leaderboardHeader === document.querySelector('.site-header')")

    page.go_back
    assert_current_path leaderboard_path(period: "historical", difficulty: "facil")
    assert_completed_visit period: "historical", difficulty: "facil"
    assert_selector ".leaderboard-tabs a[aria-current=page]", text: "Histórico"
    assert_selector :select, "Dificultad", selected: "Fácil"
    assert_filters "period" => "historical", "difficulty" => "facil"
  end

  test "blocking the identified player during frame navigation opens the blocked page" do
    visit new_player_path
    fill_in "Nombre del jugador", with: "Bloqueable"
    click_button "Crear jugador"
    assert_text "¡Bienvenido, Bloqueable!"
    visit leaderboard_path
    assert_selector ".leaderboard-current-player"
    Player.find_by!(name: "Bloqueable").block!

    select "Fácil", from: "Dificultad"

    assert_current_path blocked_player_path
    assert_selector "h1#blocked-title", text: "Tu nombre está bloqueado."
  end

  private

  # Frame rendering can finish before the promoted Turbo visit saves its history.
  def assert_completed_visit(period:, difficulty: "")
    assert_selector "html[data-ranking-period='#{period}'][data-ranking-difficulty='#{difficulty}']"
  end

  def assert_filters(expected)
    assert_equal expected, Rack::Utils.parse_nested_query(URI.parse(page.current_url).query)
  end

  def add_solve(player, cryptic:, points:)
    now = Time.current
    player.games.create!(cryptic: cryptic, status: :solved, attempts_count: 1, points: points,
      started_at: now - 60.seconds, solved_at: now, finished_at: now)
  end
end
