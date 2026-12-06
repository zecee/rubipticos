require "test_helper"

class GameAnswersTest < ActionDispatch::IntegrationTest
  setup do
    post player_path, params: { player: { name: "Jugador" } }
    post games_path, params: { difficulty: "facil" }
    @game = Game.last
  end

  test "answer form, validation, incorrect answer and persisted resolution" do
    post answer_game_path(@game), params: { answer: "SECRETO" }
    assert_response :unprocessable_entity
    assert_equal 0, @game.reload.attempts_count
    post surrender_game_path(@game)
    assert_response :unprocessable_entity
    assert_predicate @game.reload, :prepared?
    post start_game_path(@game)
    follow_redirect!
    assert_select "form[action=?][method=post]", answer_game_path(@game)
    assert_select ".answer-tiles legend", text: "Tu respuesta"
    assert_select ".answer-tiles input[type=text][required]", count: 7
    assert_select "input[aria-label='Letra 1 de 7']"
    assert_select "input[type=hidden][name=answer][value='']"
    assert_select "form[action=?][method=post]", surrender_game_path(@game)
    assert_select "p", text: /Intentos restantes: 5 de 5/
    assert_no_secrets

    [ "", " 123!? " ].each do |answer|
      post answer_game_path(@game), params: { answer: answer }
      assert_response :unprocessable_entity
      assert_select "[role=alert]", text: /No se consumió ningún intento/
      assert_equal 0, @game.reload.attempts_count
      assert_no_secrets
    end
    post answer_game_path(@game), params: { answer: "incorrecta" }
    assert_redirected_to game_path(@game)
    follow_redirect!
    assert_select "p", text: /Intentos restantes: 4 de 5/
    assert_includes response.body, "Respuesta incorrecta"
    assert_no_secrets

    travel_to(@game.started_at + 63.seconds, with_usec: true) do
      post answer_game_path(@game), params: {
        answer: " SÉ-CRÉTO! ", player_id: -1, status: "FAILED", attempts_count: 5,
        finished_at: 1.year.ago, solved_at: 1.year.ago, points: 9999
      }
      assert_redirected_to game_path(@game)
      assert_equal "solved", @game.reload.status
      assert_equal 2, @game.attempts_count
      assert_equal Time.current, @game.solved_at
      assert_equal 100, @game.points
      get game_path(@game)
      assert_select "h1", text: "¡Respuesta correcta!"
      assert_includes response.body, @game.cryptic.answer
      assert_includes response.body, @game.cryptic.explanation
      assert_select "time", text: "63 s"
      assert_select "[data-controller=game-timer]", count: 0
      assert_select "input[name=answer]", count: 0
      assert_select "a[href=?]", new_game_path, text: "Nueva partida"
      assert_select "p", text: "Puntos: 100."
      puzzle_type_scores(:anagrama).update!(points: 1000)
      travel 1.hour
      get game_path(@game)
      assert_select "time", text: "63 s"
      assert_select "p", text: "Puntos: 100."
    end
    result = @game.reload.attributes
    post surrender_game_path(@game)
    assert_response :unprocessable_entity
    post answer_game_path(@game), params: { answer: "incorrecta" }
    assert_response :unprocessable_entity
    assert_equal result, @game.reload.attributes
  end

  test "fifth error reveals result and surrender also frees assignment without replay" do
    post start_game_path(@game)
    5.times do |index|
      post answer_game_path(@game), params: { answer: "incorrecta" }
      follow_redirect!
      if index < 4
        assert_no_secrets
      else
        assert_select "h1", text: "Se agotaron los intentos"
        assert_includes response.body, @game.cryptic.answer
        assert_includes response.body, @game.cryptic.explanation
        assert_select ".result__score strong", text: "0"
      end
    end
    assert_equal "failed", @game.reload.status
    assert_equal 0, @game.points
    get new_game_path
    assert_response :success
    assert_no_difference "Game.count" do
      post games_path, params: { difficulty: "facil" }
      assert_response :unprocessable_entity
    end
    post games_path, params: { difficulty: "medio" }
    next_game = Game.last
    assert_not_equal @game.cryptic_id, next_game.cryptic_id
    post start_game_path(next_game)
    post surrender_game_path(next_game), params: { attempts_count: 5, status: "SOLVED" }
    follow_redirect!
    assert_select "h1", text: "Te rendiste"
    assert_includes response.body, next_game.cryptic.answer
    assert_select ".result__score strong", text: "0"
    assert_equal 0, next_game.reload.attempts_count
    assert_nil next_game.solved_at
    assert_equal 0, next_game.points
    get new_game_path
    assert_response :success
    get game_path(@game)
    assert_response :success
  end

  test "finished solved games permit new assignment" do
    post start_game_path(@game)
    post answer_game_path(@game), params: { answer: "SECRETO" }
    assert_difference "Game.count", 1 do
      post games_path, params: { difficulty: "medio" }
    end
    assert_redirected_to game_path(Game.last)
  end

  test "other players and anonymous browsers cannot submit answers surrender or see results" do
    browser = open_session
    [ answer_game_path(@game), surrender_game_path(@game) ].each do |path|
      browser.post path, params: { answer: "SECRETO" }
      browser.assert_redirected_to new_player_path
    end
    browser.post player_path, params: { player: { name: "Otro jugador" } }
    @game.start!
    [ answer_game_path(@game), surrender_game_path(@game) ].each do |path|
      browser.post path, params: { answer: "SECRETO", player_id: @game.player_id }
      browser.assert_response :not_found
    end
    assert_equal 0, @game.reload.attempts_count
    assert_predicate @game, :in_progress?
    @game.surrender!
    browser.get game_path(@game)
    browser.assert_response :not_found
    assert_not_includes browser.response.body, @game.cryptic.explanation
  end

  test "answer and surrender enforce CSRF and cannot be invoked by GET" do
    @game.start!
    previous_protection = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    [ answer_game_path(@game), surrender_game_path(@game) ].each do |path|
      post path, params: { answer: "SECRETO" }
      assert_response :unprocessable_entity
      assert_predicate @game.reload, :in_progress?
      get path
      assert_response :not_found
    end
    assert_equal 0, @game.reload.attempts_count
    get game_path(@game)
    token = css_select("form[action='#{surrender_game_path(@game)}'] input[name=authenticity_token]").first["value"]
    post surrender_game_path(@game), params: { authenticity_token: token }
    assert_redirected_to game_path(@game)
    assert_equal "surrendered", @game.reload.status
  ensure
    ActionController::Base.allow_forgery_protection = previous_protection
  end

  private

  def assert_no_secrets
    [ @game.cryptic.answer, @game.cryptic.hint, @game.cryptic.explanation ].each do |secret|
      assert_not_includes response.body, secret
    end
  end
end
