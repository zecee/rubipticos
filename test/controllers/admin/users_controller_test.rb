
require "test_helper"

module Admin
  class UsersControllerTest < ActionDispatch::IntegrationTest
    setup do
      sign_in_as users(:one)
    end

    test "index lists every user with role and state" do
      get admin_users_path

      assert_response :success
      assert_select "tr##{dom_id(users(:two))}", text: /Editor de puntajes/
      assert_select "tr##{dom_id(users(:inactive))}", text: /Inactivo/
    end

    test "creates a user with a generated password" do
      assert_difference "User.count", 1 do
        post admin_users_path, params: {
          user: {
            email_address: "nuevo@example.com",
            role: "score_editor"
          }
        }
      end

      assert_redirected_to admin_users_path

      user = User.find_by!(email_address: "nuevo@example.com")
      assert user.score_editor?
      assert user.active?

      generated_password = flash[:notice].match(/contraseña es: (\w+)/)[1]
      assert user.authenticate(generated_password)
    end

    test "rerenders the form when the user is invalid" do
      assert_no_difference "User.count" do
        post admin_users_path, params: {
          user: {
            email_address: "",
            role: "admin"
          }
        }
      end

      assert_response :unprocessable_entity
      assert_select ".admin-flash--alert"
    end

    test "updates email and role keeping the password when left blank" do
      user = users(:two)

      patch admin_user_path(user), params: {
        user: {
          email_address: "editor@example.com",
          password: "",
          password_confirmation: "",
          role: "admin"
        }
      }

      assert_redirected_to admin_users_path

      user.reload
      assert_equal "editor@example.com", user.email_address
      assert user.admin?
      assert user.authenticate("password")
    end

    test "updates user without changing the password" do
      user = users(:two)

      patch admin_user_path(user), params: {
        user: {
          email_address: "editor@example.com",
          role: "admin"
        }
      }

      assert_redirected_to admin_users_path

      user.reload
      assert_equal "editor@example.com", user.email_address
      assert user.admin?
      assert user.authenticate("password")
    end
  end
end
