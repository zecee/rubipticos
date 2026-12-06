require "test_helper"

class NotFoundResponsesTest < ActionDispatch::IntegrationTest
  test "the Chrome DevTools JSON probe returns 404 without a template" do
    get "/.well-known/appspecific/com.chrome.devtools.json"

    assert_response :not_found
    assert_empty response.body
  end

  test "unknown public routes support non-HTML formats and JSON Accept headers" do
    %w[json xml png].each do |format|
      get "/missing-resource.#{format}"
      assert_response :not_found
      assert_empty response.body
    end

    get "/missing-resource", headers: { "Accept" => "application/json" }
    assert_response :not_found
    assert_empty response.body
  end

  test "a missing game requested as JSON returns 404" do
    post player_path, params: { player: { name: "Jugador" } }

    get game_path(-1, format: :json)

    assert_response :not_found
    assert_empty response.body
  end

  test "unknown admin routes return an empty 404 for non-HTML requests" do
    [ users(:one), users(:two) ].each do |user|
      sign_in_as user
      get "/admin/missing-resource.json"

      assert_response :not_found
      assert_empty response.body
    end
  end

  test "a missing admin record requested as JSON returns 404" do
    sign_in_as users(:one)

    get admin_cryptic_path(-1, format: :json)

    assert_response :not_found
    assert_empty response.body
  end

  test "unknown HTML admin routes still show their error page" do
    sign_in_as users(:one)

    get "/admin/missing-resource"

    assert_response :not_found
    assert_select "h1", text: "Esta casilla no existe"
    assert_select ".admin-nav"
  end
end
