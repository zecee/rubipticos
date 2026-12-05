# app/controllers/errors_controller.rb
class ErrorsController < PublicController
  def not_found
    render_not_found
  end
end
