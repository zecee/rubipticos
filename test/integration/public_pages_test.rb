require "test_helper"

class PublicPagesTest < ActionDispatch::IntegrationTest
  test "instructions are public and reachable from every public screen" do
    [ root_path, new_player_path, instructions_path ].each do |path|
      get path
      assert_response :success
      assert_select "nav a[href=?]", instructions_path, text: "Cómo se juega"
      assert_select "a[href='#contenido']", text: "Saltar al contenido"
      assert_select "main#contenido", count: 1
      assert_select "[data-controller=theme] button.theme-toggle[type=button][aria-label='Modo oscuro'][data-action='theme#toggle']"
      assert_select "head script[src*='/theme-'][data-turbo-track=reload]"
      assert_predicate cookies[:player_token], :blank?
    end

    assert_select "title", text: "Cómo se juega · Rubípticos"
    assert_select "nav a[aria-current=page]", text: "Cómo se juega"
    assert_select ".guide-hints li", count: 4
    assert_select "a[href=?]", new_game_path, text: "Vamos a jugar"
  end

  test "home preserves the configured welcome text and escapes markup" do
    AppSetting.instance.update!(welcome_text: "Una bienvenida propia <script>alert('x')</script>")

    get root_path

    assert_response :success
    assert_select ".home-hero__welcome", text: /Una bienvenida propia/
    assert_select ".home-hero__welcome script", count: 0
    assert_select "a[href=?]", new_player_path, text: "Crear mi jugador"
  end

  test "identified players can rename or start a new identity from their profile" do
    post player_path, params: { player: { name: "Curiosa" } }
    get edit_player_path

    assert_response :success
    assert_select "nav a[href=?][aria-current=page] strong", edit_player_path, text: "Curiosa"
    assert_select "form[action=?] input[name='player[name]'][value=Curiosa]", player_path
    assert_select "a[href=?]", new_identity_player_path, text: "Empezar como otro jugador"
    assert_select "nav a[href=?]", instructions_path
  end

  test "unknown public pages offer a way back home" do
    get "/una-casilla-inexistente"

    assert_response :not_found
    assert_select "h1", text: "Esta casilla no existe"
    assert_select "a[href=?]", root_path, text: "Ir al inicio"
    assert_select "nav a[href=?]", instructions_path
  end
end
