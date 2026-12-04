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
      User.stub :generate_password, "Clave1234567" do
        assert_difference "User.count", 1 do
          post admin_users_path, params: {
            user: {
              email_address: "nuevo@example.com",
              role: "score_editor"
            }
          }
        end
      end

      assert_redirected_to admin_users_path

      user = User.find_by!(email_address: "nuevo@example.com")
      assert user.score_editor?
      assert user.active?
      assert user.authenticate("Clave1234567")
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

    test "does not change the password through update" do
      user = users(:two)

      patch admin_user_path(user), params: {
        user: {
          password: "otraclave1",
          password_confirmation: "otraclave1"
        }
      }

      assert_redirected_to admin_users_path
      assert user.reload.authenticate("password")
      assert_not user.authenticate("otraclave1")
    end

    test "resets the password with a generated password" do
      user = users(:two)

      User.stub :generate_password, "Nueva1234567" do
        post reset_password_admin_user_path(user)
      end

      assert_redirected_to admin_users_path

      user.reload
      assert user.authenticate("Nueva1234567")
      assert_not user.authenticate("password")
    end
  end
end
