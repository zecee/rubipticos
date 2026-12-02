require "test_helper"

class GameHintsFlowTest < ActionDispatch::IntegrationTest
  setup do
    post player_path, params: { player: { name: "Jugador" } }
    post games_path, params: { difficulty: "facil" }
    @game = Game.last
  end

  test "reveals four hints in order and persists them across reloads without leaking the solution" do
    get game_path(@game)
    assert_select "form[action=?]", hint_game_path(@game), count: 0
    assert_not_includes response.body, @game.cryptic.clue
    post start_game_path(@game)
    follow_redirect!
    assert_select "form[action=?][method=post]", hint_game_path(@game)
    assert_select "mark", count: 0
    assert_not_includes response.body, "Anagrama"
    assert_no_solution

    4.times do |index|
      post hint_game_path(@game), params: { hints_used: 4, level: 4, status: "SOLVED", attempts_count: 5 }
      assert_redirected_to game_path(@game)
      follow_redirect!
      assert_equal index + 1, @game.reload.hints_used
      assert_equal 0, @game.attempts_count
      assert_includes response.body, "Anagrama"
      assert_select "mark", text: "algo desconocido", count: index >= 1 ? 1 : 0
      assert_select "mark", text: "revuelto", count: index >= 2 ? 1 : 0
      assert_select "mark", text: "CERSETO", count: index >= 2 ? 1 : 0
      assert_select "strong", text: "Indicador:", count: index >= 2 ? 1 : 0
      assert_select "strong", text: "Material:", count: index >= 2 ? 1 : 0
      if index == 3
        assert_includes response.body, @game.cryptic.hint
        assert_select "form[action=?]", hint_game_path(@game), count: 0
      end
      assert_no_solution(hint_visible: index == 3)
    end
    get game_path(@game)
    assert_includes response.body, @game.cryptic.hint
    assert_select "mark", count: 3
    assert_select "p", text: /Pistas usadas: 4 de 4/
    post hint_game_path(@game)
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: "Ya pediste las cuatro pistas de esta partida."
    assert_equal 4, @game.reload.hints_used
  end

  test "prepared and finished games reject hint requests" do
    post hint_game_path(@game)
    assert_response :unprocessable_entity
    assert_not_includes response.body, @game.cryptic.clue
    assert_equal 0, @game.reload.hints_used
    post start_game_path(@game)
    post hint_game_path(@game)
    post surrender_game_path(@game)
    attributes = @game.reload.attributes
    post hint_game_path(@game)
    assert_response :unprocessable_entity
    assert_select "form[action=?]", hint_game_path(@game), count: 0
    assert_select "p", text: /Pistas utilizadas: 1 de 4/
    assert_equal attributes, @game.reload.attributes
  end

  test "another browser resumes the same unlocked hints and a new game starts with none" do
    @game.start!.reveal_hint!
    browser = open_session
    browser.cookies[:player_token] = cookies[:player_token]
    browser.get new_game_path
    browser.follow_redirect!
    browser.assert_select "p", text: /Pistas usadas: 1 de 4/
    browser.assert_select "mark", count: 0
    @game.answer!(answer: "SECRETO")
    post games_path, params: { difficulty: "medio" }
    assert_redirected_to game_path(Game.last)
    assert_equal 0, Game.last.hints_used
  end

  test "anonymous browsers and other players cannot reveal hints" do
    @game.start!
    browser = open_session
    browser.post hint_game_path(@game)
    browser.assert_redirected_to new_player_path
    browser.post player_path, params: { player: { name: "Otro jugador" } }
    browser.post hint_game_path(@game), params: { player_id: @game.player_id }
    browser.assert_response :not_found
    assert_not_includes browser.response.body, @game.cryptic.hint
    assert_equal 0, @game.reload.hints_used
  end

  test "hints require POST and a CSRF token" do
    @game.start!
    previous_protection = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    get hint_game_path(@game)
    assert_response :not_found
    post hint_game_path(@game)
    assert_response :unprocessable_entity
    assert_equal 0, @game.reload.hints_used
    get game_path(@game)
    token = css_select("form[action='#{hint_game_path(@game)}'] input[name=authenticity_token]").first["value"]
    post hint_game_path(@game), params: { authenticity_token: token }
    assert_redirected_to game_path(@game)
    assert_equal 1, @game.reload.hints_used
  ensure
    ActionController::Base.allow_forgery_protection = previous_protection
  end

  test "catalog markup is escaped and double definitions and missing optional fields are usable" do
    @game.cryptic.update!(
      puzzle_type: "doble_definicion", clue: "<script>alert('x')</script> Felino o herramienta",
      definitions: [ "Felino", "herramienta" ], indicators: [], material: [], hint: nil
    )
    @game.start!
    4.times { @game.reveal_hint! }
    get game_path(@game)
    assert_response :success
    assert_select "h2 script", count: 0
    assert_select "mark", text: "Felino"
    assert_select "mark", text: "herramienta"
    assert_includes response.body, "&lt;script&gt;"
    assert_includes response.body, "Doble definición"
    assert_includes response.body, "Este críptico no tiene indicador."
    assert_includes response.body, "Este críptico no tiene material."
    assert_includes response.body, "Este críptico no tiene ayuda adicional."
  end

  private

  def assert_no_solution(hint_visible: false)
    assert_not_includes response.body, @game.cryptic.answer
    assert_not_includes response.body, @game.cryptic.explanation
    assert_not_includes response.body, @game.cryptic.hint unless hint_visible
  end
end
