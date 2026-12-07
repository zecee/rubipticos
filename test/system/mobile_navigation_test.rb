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
end
