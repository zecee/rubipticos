require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup { @user = users(:one) }

  test "new" do
    get new_session_path
    assert_response :success
    assert_select "body.admin-auth .admin-auth__card form[action=?]", session_path
  end

  test "create with valid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "password" }

    assert_redirected_to admin_root_path
    assert cookies[:session_id]
  end

  test "create with invalid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "wrong" }

    assert_response :unprocessable_entity
    assert_nil cookies[:session_id]
    assert_select ".admin-auth__card [role=alert]", text: "Email y/o contraseña incorrectos."
  end

  test "create rejects an inactive user" do
    post session_path, params: { email_address: users(:inactive).email_address, password: "password" }

    assert_response :unprocessable_entity
    assert_nil cookies[:session_id]
    assert_select ".admin-auth__card [role=alert]", text: "Tu usuario está desactivado. Contactá a un administrador."
  end

  test "destroy" do
    sign_in_as(User.take)

    delete session_path

    assert_redirected_to new_session_path
    assert_empty cookies[:session_id]
  end
end
