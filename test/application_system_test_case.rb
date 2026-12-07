require "test_helper"

WebMock.disable_net_connect!(allow_localhost: true)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ] do |options|
    options.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"].present?
  end

  setup do
    # Capybara 3.40 clears origin '*', which newer Chrome versions reject.
    # A fresh browser per test also isolates cookies and browser storage.
    Capybara.current_session.driver.define_singleton_method(:reset!) { quit }
  end
end
