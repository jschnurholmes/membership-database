require 'test_helper'

class AccountPasswordTest < ActionDispatch::IntegrationTest
  NEW_PASSWORD = 'a-brand-new-passphrase'.freeze

  setup do
    @user = create_user(role: 'viewer')
    post user_session_path, params: { user: { email: @user.email, password: Factories::DEFAULT_PASSWORD } }
    assert_redirected_to root_path
  end

  test 'the right current password and a confirmed new one change the password and keep you signed in' do
    assert_emails 1 do
      patch account_password_path, params: { user: { current_password: Factories::DEFAULT_PASSWORD, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD } }
    end

    assert_redirected_to edit_account_password_path
    follow_redirect!
    assert_response :success, 'Changing your own password should not sign you out; see bypass_sign_in in AccountPasswordsController#update'
    assert_includes response.body, 'Your password was changed.'
    assert @user.reload.valid_password?(NEW_PASSWORD)
    assert_equal [@user.email], ActionMailer::Base.deliveries.last.to, 'The password-change notification should go to the user'
  end

  test 'a wrong current password is refused' do
    patch account_password_path, params: { user: { current_password: 'not-my-password', password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD } }

    assert_response :unprocessable_entity
    assert_includes response.body, 'Current password is invalid'
    assert @user.reload.valid_password?(Factories::DEFAULT_PASSWORD)
  end

  test 'a blank new password is refused rather than silently ignored' do
    patch account_password_path, params: { user: { current_password: Factories::DEFAULT_PASSWORD, password: '', password_confirmation: '' } }

    assert_response :unprocessable_entity, 'update_with_password treats a blank password as no change; the controller must report it'
    assert_includes response.body, "Password can&#39;t be blank"
    assert @user.reload.valid_password?(Factories::DEFAULT_PASSWORD)
  end

  test 'a confirmation that does not match is refused' do
    patch account_password_path, params: { user: { current_password: Factories::DEFAULT_PASSWORD, password: NEW_PASSWORD, password_confirmation: 'something-else-entirely' } }

    assert_response :unprocessable_entity
    assert_includes response.body, 'Password confirmation doesn&#39;t match Password'
    assert @user.reload.valid_password?(Factories::DEFAULT_PASSWORD)
  end

  test 'a new password shorter than 8 characters is refused' do
    patch account_password_path, params: { user: { current_password: Factories::DEFAULT_PASSWORD, password: 'short', password_confirmation: 'short' } }

    assert_response :unprocessable_entity
    assert_includes response.body, 'Password is too short (minimum is 8 characters)'
  end

  test 'the change password form cannot be used to change your own role' do
    patch account_password_path, params: { user: { current_password: Factories::DEFAULT_PASSWORD, password: NEW_PASSWORD,
                                                   password_confirmation: NEW_PASSWORD, role: 'admin' } }

    assert_redirected_to edit_account_password_path
    assert_equal 'viewer', @user.reload.role,
                 'A viewer promoted themselves to admin through Change password; check the permitted params in AccountPasswordsController#update'
  end

end
