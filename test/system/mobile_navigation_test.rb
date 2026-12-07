require "application_system_test_case"

class MobileNavigationTest < ApplicationSystemTestCase
  test "the hamburger opens the links and closes with Escape an outside click or navigation" do
    use_mobile_viewport
    visit root_path
    assert_selector "button.navigation-toggle[aria-expanded=false][aria-controls=public-navigation]"
    assert_no_selector "nav#public-navigation"
    assert_selector "button.theme-toggle"

    find("button.navigation-toggle").click

    assert_selector "button.navigation-toggle[aria-expanded=true][aria-label='Cerrar menú']"
    assert_selector "nav#public-navigation .site-nav__link", count: 4
    assert_selector "nav#public-navigation", text: "Mi racha"
    assert_no_selector "turbo-frame#navigation-streak", visible: :all
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")

    find("body").send_keys(:escape)
    assert_no_selector "nav#public-navigation"
    assert_equal "public-navigation-toggle", page.evaluate_script("document.activeElement.id")

    find("button.navigation-toggle").click
    find("main h1").click
    assert_no_selector "nav#public-navigation"

    find("button.navigation-toggle").click
    within "nav#public-navigation" do
      click_link "Cómo se juega"
    end
    assert_current_path instructions_path
    assert_selector "button.navigation-toggle[aria-expanded=false]"
    assert_no_selector "nav#public-navigation"
  end

  test "desktop and mobile navigation stay usable when the viewport changes" do
    visit leaderboard_path
    assert_selector "nav#public-navigation .site-nav__link", count: 4
    assert_no_selector "button.navigation-toggle"

    use_mobile_viewport
    assert_selector "button.navigation-toggle[aria-expanded=false]"
    assert_no_selector "nav#public-navigation"
    find("button.navigation-toggle").click
    assert_selector "nav#public-navigation"

    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
    page.current_window.resize_to(1400, 1000)
    assert_selector "nav#public-navigation .site-nav__link", count: 4
    assert_no_selector "button.navigation-toggle"

    use_mobile_viewport(width: 320)
    assert_selector "button.navigation-toggle[aria-expanded=false]"
    assert_no_selector "nav#public-navigation"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
  end

  test "the player's badge loads once on opening refreshes on reopening and links to the streak page" do
    use_mobile_viewport
    player = register_player
    add_solve(player, cryptic: cryptics(:easy), at: 1.day.ago)
    assert_no_selector "turbo-frame#navigation-streak[complete]", visible: :all
    assert_no_selector "turbo-frame#navigation-streak[busy]", visible: :all
    page.execute_script(<<~JS)
      window.navigationStreakRequests = 0
      document.addEventListener("turbo:before-fetch-request", event => {
        if (event.target.id === "navigation-streak") window.navigationStreakRequests++
      })
    JS

    find("button.navigation-toggle").click

    assert_selector "turbo-frame#navigation-streak[complete] .navigation-streak__count", text: "1 día"
    assert_equal 1, page.evaluate_script("window.navigationStreakRequests")
    assert_current_path root_path
    find("button.navigation-toggle").click
    add_solve(player, cryptic: cryptics(:medium), at: Time.current)

    find("button.navigation-toggle").click

    assert_selector "turbo-frame#navigation-streak[complete] .navigation-streak__count", text: "2 días"
    assert_equal 2, page.evaluate_script("window.navigationStreakRequests")
    assert_current_path root_path
    find(".navigation-streak__count").click

    assert_current_path streak_path
    assert_selector "h1", text: "Mi racha."
    assert_selector "#current-streak .streak-card__count", text: "2 días"
    assert_no_selector "nav#public-navigation"
  end

  test "desktop navigation does not load the hidden streak badge" do
    register_player
    assert_selector "nav#public-navigation .site-nav__link", count: 4
    assert_no_selector "turbo-frame#navigation-streak"
    assert_no_selector "turbo-frame#navigation-streak[busy], turbo-frame#navigation-streak[complete]", visible: :all
    requests = page.evaluate_script(<<~JS)
      performance.getEntriesByType("resource").filter(entry => new URL(entry.name).pathname === "/streak").length
    JS
    assert_equal 0, requests
  end

  test "a lost identity during menu loading opens the full registration page" do
    use_mobile_viewport
    register_player
    page.driver.browser.manage.delete_cookie("player_token")

    find("button.navigation-toggle").click

    assert_current_path new_player_path
    assert_selector "input[name='player[name]']"
    assert_no_selector "turbo-frame#navigation-streak", visible: :all
  end

  private

  def register_player
    visit new_player_path
    fill_in "Nombre del jugador", with: "Rachero"
    click_button "Crear jugador"
    assert_text "¡Bienvenido, Rachero!"
    Player.find_by!(name: "Rachero")
  end

  def add_solve(player, cryptic:, at:)
    player.games.create!(cryptic: cryptic, status: :solved, points: 105, attempts_count: 1,
      started_at: at - 60.seconds, solved_at: at, finished_at: at)
  end
end
