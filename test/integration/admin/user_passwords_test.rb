require 'test_helper'

module Admin
  class UserPasswordsTest < ActionDispatch::IntegrationTest

    NEW_PASSWORD = 'set-by-an-admin-123'.freeze

    setup do
      @admin = create_user(role: 'admin')
      @target = create_user(role: 'viewer', email: 'target@example.com')
    end

    test 'the form suggests a random 20-character password' do
      sign_in @admin

      get edit_admin_user_password_path(@target)

      assert_response :success
      assert_select 'input[name="user[password]"]' do |inputs|
        assert_match(/\A[A-Za-z0-9]{20}\z/, inputs.first['value'])
      end
    end

    test "setting a password signs the user out of their existing session" do
      target_session = open_session
      target_session.post user_session_path, params: { user: { email: @target.email, password: Factories::DEFAULT_PASSWORD } }
      target_session.get memberships_path
      target_session.assert_response :success

      sign_in @admin
      patch admin_user_password_path(@target), params: { user: { password: NEW_PASSWORD } }
      assert_redirected_to admin_users_path
      assert_equal 'The password for target@example.com was changed, and they were signed out everywhere.', flash[:notice]

      target_session.get memberships_path
      target_session.assert_redirected_to new_user_session_path,
                                          'The page promises the user is signed out everywhere; Devise does this by keying the session to the password salt'
      assert @target.reload.valid_password?(NEW_PASSWORD)
    end

    test 'setting a password cancels a pending reset link and clears a pending invitation' do
      @target.update_columns(invitation_pending: true)
      post user_password_path, params: { user: { email: @target.email } }
      reset_token = ActionMailer::Base.deliveries.last.body.encoded[/reset_password_token=([^"&\s]+)/, 1]
      assert reset_token

      sign_in @admin
      patch admin_user_password_path(@target), params: { user: { password: NEW_PASSWORD } }
      sign_out :user

      assert_nil @target.reload.reset_password_token, 'An unused reset or invitation link must stop working once an admin sets the password'
      assert_not @target.invitation_pending?, 'A user with a password set no longer has an invitation to send'
      put user_password_path, params: { user: { reset_password_token: CGI.unescape(reset_token), password: 'hijacked-password', password_confirmation: 'hijacked-password' } }
      assert @target.reload.valid_password?(NEW_PASSWORD)
    end

    test 'setting a password emails the user that it changed' do
      sign_in @admin

      assert_emails 1 do
        patch admin_user_password_path(@target), params: { user: { password: NEW_PASSWORD } }
      end

      mail = ActionMailer::Base.deliveries.last
      assert_equal ['target@example.com'], mail.to
      assert_equal I18n.t('devise.mailer.password_change.subject'), mail.subject
    end

    test 'a password that is too short is refused with the error shown' do
      sign_in @admin

      patch admin_user_password_path(@target), params: { user: { password: 'short' } }

      assert_response :unprocessable_entity
      assert_includes response.body, 'Password is too short (minimum is 8 characters)'
      assert @target.reload.valid_password?(Factories::DEFAULT_PASSWORD)
    end

    test 'a blank password is refused' do
      sign_in @admin

      patch admin_user_password_path(@target), params: { user: { password: '' } }

      assert_response :unprocessable_entity
      assert @target.reload.valid_password?(Factories::DEFAULT_PASSWORD)
    end

    test "managers can't set passwords and admins can't set their own here" do
      sign_in create_user(role: 'manager')
      patch admin_user_password_path(@target), params: { user: { password: NEW_PASSWORD } }
      assert_forbidden

      sign_in @admin
      patch admin_user_password_path(@admin), params: { user: { password: NEW_PASSWORD } }
      assert_forbidden 'Admins change their own password on Change password, which asks for the current one'

      assert @target.reload.valid_password?(Factories::DEFAULT_PASSWORD)
      assert @admin.reload.valid_password?(Factories::DEFAULT_PASSWORD)
    end
  end
end
