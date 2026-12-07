require "application_system_test_case"

class StreakNavigationTest < ApplicationSystemTestCase
  test "the player can open their streak solve a game and see the updated summary" do
    register_player
    click_link "Mi racha"
    assert_current_path streak_path
    assert_selector "#current-streak .streak-card__count", text: "0 días"

    click_link "Jugar o retomar partida"
    choose "difficulty_facil", allow_label_click: true
    click_button "Asignar críptico"
    click_button "Jugar"
    cryptics(:easy).answer.chars.each_with_index do |letter, index|
      fill_in "answer-letter-#{index + 1}", with: letter
    end
    click_button "Responder"
    assert_selector "h1", text: "¡Respuesta correcta!"

    click_link "Mi racha"

    assert_current_path streak_path
    assert_selector "#current-streak .streak-card__count", text: "1 día"
    assert_selector "#best-streak .streak-card__count", text: "1 día"
  end

  test "the summary fits a mobile viewport and supports dark mode" do
    use_mobile_viewport
    register_player
    find("button.navigation-toggle").click
    click_link "Mi racha"
    assert_selector "#current-streak .streak-card__count", text: "0 días"
    assert_selector "#best-streak .streak-card__count", text: "0 días"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
    page.execute_script("localStorage.setItem('rubipticos-theme', 'light'); window.dispatchEvent(new Event('storage'))")
    assert_selector "html[data-theme=light]"

    find("button.theme-toggle[aria-pressed=false]").click

    assert_selector "html[data-theme=dark]"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
  end

  private

  def register_player
    visit new_player_path
    fill_in "Nombre del jugador", with: "Constante"
    click_button "Crear jugador"
    assert_text "¡Bienvenido, Constante!"
  end
end
