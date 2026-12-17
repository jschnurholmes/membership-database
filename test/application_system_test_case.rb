require 'test_helper'

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # A Selenium server in another container reaches this app at CAPYBARA_APP_HOST.
  if ENV['SELENIUM_REMOTE_URL'].present?
    driven_by :selenium, using: :headless_chrome, screen_size: [1400, 1000],
                         options: { browser: :remote, url: ENV['SELENIUM_REMOTE_URL'] }
    Capybara.server_host = '0.0.0.0'
    Capybara.app_host = "http://#{ENV.fetch('CAPYBARA_APP_HOST')}"
    Capybara.always_include_port = true
  else
    driven_by :selenium, using: :headless_chrome, screen_size: [1400, 1000]
  end

  def sign_in_through_form(user, password: Factories::DEFAULT_PASSWORD)
    visit new_user_session_path
    fill_in 'Email', with: user.email
    fill_in 'Password', with: password
    click_on 'Sign in'
    assert_no_current_path new_user_session_path, wait: 5
  end
end
