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

    choose_difficulty "Fácil"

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

    choose_difficulty "Fácil"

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
    assert_selector "#difficulty-selection", text: "Fácil", exact_text: true
    assert_selector "input[name=difficulty][value=facil]:checked", visible: :all
    assert_filters "period" => "historical", "difficulty" => "facil"
  end

  test "blocking the identified player during frame navigation keeps the leaderboard usable" do
    visit new_player_path
    fill_in "Nombre del jugador", with: "Bloqueable"
    click_button "Crear jugador"
    assert_text "¡Bienvenido, Bloqueable!"
    visit leaderboard_path
    assert_selector ".leaderboard-current-player"
    Player.find_by!(name: "Bloqueable").block!

    choose_difficulty "Fácil"

    assert_selector "#difficulty-selection", text: "Fácil", exact_text: true
    assert_no_selector ".leaderboard-current-player"
    assert_current_path leaderboard_path, ignore_query: true
    assert_filters "period" => "weekly", "difficulty" => "facil"
  end

  test "mobile difficulty options stay anchored to their field and apply the selected value" do
    use_mobile_viewport
    medium = Player.create!(name: "Medio")
    add_solve(medium, cryptic: cryptics(:medium), points: 200)
    visit leaderboard_path
    find(".difficulty-picker summary").click
    assert_selector "details.difficulty-picker[open] .difficulty-picker__options"
    assert_picker_position

    page.execute_script("window.scrollBy(0, 60)")
    assert_picker_position
    use_mobile_viewport(width: 320)
    assert_picker_position
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")

    find("body").send_keys(:escape)
    assert_no_selector "details.difficulty-picker[open]"
    assert page.evaluate_script("document.activeElement === document.querySelector('.difficulty-picker summary')")

    choose_difficulty "Fácil"
    assert_selector "#leaderboard-player-#{medium.id} .leaderboard-points", text: "0", exact_text: true
    assert_selector "#difficulty-selection", text: "Fácil", exact_text: true
    assert_no_selector "details.difficulty-picker[open]"
    assert_filters "period" => "weekly", "difficulty" => "facil"
  end

  test "the difficulty dropdown closes outside and supports keyboard selection" do
    use_mobile_viewport
    visit leaderboard_path
    find(".difficulty-picker summary").click
    find("#leaderboard-title").click
    assert_no_selector "details.difficulty-picker[open]"

    find(".difficulty-picker summary").send_keys(:enter)
    assert_selector "details.difficulty-picker[open]"
    find("input[name=difficulty][value=facil]").send_keys(:space)
    assert_selector "#difficulty-selection", text: "Fácil", exact_text: true
    assert_no_selector "details.difficulty-picker[open]"
    assert_filters "period" => "weekly", "difficulty" => "facil"
  end

  private

  def assert_picker_position
    bounds = page.evaluate_script(<<~JS)
      (() => {
        const picker = document.querySelector(".difficulty-picker")
        return {
          trigger: picker.querySelector("summary").getBoundingClientRect().toJSON(),
          options: picker.querySelector(".difficulty-picker__options").getBoundingClientRect().toJSON(),
          viewport: window.innerWidth
        }
      })()
    JS
    assert_in_delta bounds["trigger"]["left"], bounds["options"]["left"], 1
    assert_operator bounds["options"]["top"], :>=, bounds["trigger"]["bottom"]
    assert_operator bounds["options"]["right"], :<=, bounds["viewport"]
  end

  def choose_difficulty(label)
    find(".difficulty-picker summary").click
    find("label.difficulty-picker__option", text: label, exact_text: true).click
  end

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
