require 'test_helper'

class AuthenticationTest < ActionDispatch::IntegrationTest
  NEW_PASSWORD = 'a-brand-new-passphrase'.freeze

  test 'valid credentials sign the user in' do
    user = create_user(role: 'viewer', email: 'ada@example.com')

    post user_session_path, params: { user: { email: 'ada@example.com', password: Factories::DEFAULT_PASSWORD } }

    assert_redirected_to root_path
    get memberships_path
    assert_response :success
    assert_equal 1, user.reload.sign_in_count
  end

  test 'the email is matched ignoring case and surrounding spaces' do
    create_user(role: 'viewer', email: 'ada@example.com')

    post user_session_path, params: { user: { email: "  ADA@Example.COM \t", password: Factories::DEFAULT_PASSWORD } }

    assert_redirected_to root_path, 'Devise case_insensitive_keys and strip_whitespace_keys should normalize the sign-in email (config/initializers/devise.rb)'
  end

  test 'a wrong password is refused' do
    create_user(role: 'viewer', email: 'ada@example.com')

    post user_session_path, params: { user: { email: 'ada@example.com', password: 'wrong-password' } }

    assert_includes flash[:alert].to_s, I18n.t('devise.failure.invalid', authentication_keys: 'Email')
    assert_not_signed_in
  end

  test 'a deactivated user is refused with the deactivated message, even with the right password' do
    create_user(role: 'viewer', email: 'ada@example.com', deactivated_at: 1.day.ago)

    post user_session_path, params: { user: { email: 'ada@example.com', password: Factories::DEFAULT_PASSWORD } }
    follow_redirect! if response.redirect?

    assert_includes response.body, I18n.t('devise.failure.deactivated'),
                    'Deactivated users should be told to contact an administrator; see User#inactive_message and devise.en.yml'
    assert_not_signed_in
  end

  test 'a deleted user cannot sign in' do
    create_user(role: 'viewer', email: 'ada@example.com').discard

    post user_session_path, params: { user: { email: 'ada@example.com', password: Factories::DEFAULT_PASSWORD } }

    assert_includes flash[:alert].to_s, I18n.t('devise.failure.not_found_in_database', authentication_keys: 'Email')
    assert_not_signed_in
  end

  test 'signing out ends the session' do
    user = create_user(role: 'viewer')
    sign_in_with_form(user)

    delete destroy_user_session_path

    assert_not_signed_in
  end

  test 'a signed-in user is cut off on their next request once deactivated' do
    viewer = create_user(role: 'viewer')
    admin = create_user(role: 'admin')
    viewer_session = open_session
    sign_in_with_form(viewer, session: viewer_session)

    admin_session = open_session
    sign_in_with_form(admin, session: admin_session)
    admin_session.patch deactivate_admin_user_path(viewer)
    assert viewer.reload.deactivated?

    viewer_session.get memberships_path
    viewer_session.assert_redirected_to new_user_session_path,
                                        'Deactivation must end existing sessions, not just block new sign-ins; see User#active_for_authentication?'
  end

  test 'a signed-in user is cut off on their next request once deleted' do
    viewer = create_user(role: 'viewer')
    sign_in_with_form(viewer)

    viewer.discard

    get memberships_path
    assert_redirected_to new_user_session_path, 'A deleted user should no longer be found for their session (SoftDeletable default scope)'
  end

  test 'password reset: the emailed link sets a new password and signs the user in' do
    user = create_user(role: 'viewer', email: 'ada@example.com')

    assert_emails 1 do
      post user_password_path, params: { user: { email: 'ada@example.com' } }
    end
    token = token_from_last_email

    get edit_user_password_path(reset_password_token: token)
    assert_response :success
    put user_password_path, params: { user: { reset_password_token: token, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD } }

    assert_redirected_to root_path
    get memberships_path
    assert_response :success, 'Completing a reset should leave the user signed in'
    assert user.reload.valid_password?(NEW_PASSWORD)
    assert_not user.valid_password?(Factories::DEFAULT_PASSWORD)
  end

  test 'password reset link expires after Devise.reset_password_within' do
    user = create_user(role: 'viewer', email: 'ada@example.com')
    post user_password_path, params: { user: { email: 'ada@example.com' } }
    token = token_from_last_email

    travel Devise.reset_password_within + 1.minute
    put user_password_path, params: { user: { reset_password_token: token, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD } }

    assert_includes response.body, 'has expired'
    assert_not user.reload.valid_password?(NEW_PASSWORD)
  end

  test 'an invitation email lets the invitee choose a password and sign in' do
    admin = create_user(role: 'admin')
    sign_in admin

    assert_emails 1 do
      post admin_users_path, params: { user: { email: 'newcomer@example.com', role: 'viewer' } }
    end
    invitee = User.find_by!(email: 'newcomer@example.com')
    mail = ActionMailer::Base.deliveries.last
    assert_equal ['newcomer@example.com'], mail.to
    assert_equal 'Your CD*NY Membership Database account', mail.subject
    assert_not invitee.invitation_pending?, 'A delivered invitation should clear the Not sent badge'
    token = token_from_last_email
    sign_out :user

    put user_password_path, params: { user: { reset_password_token: token, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD } }
    assert_redirected_to root_path
    delete destroy_user_session_path

    sign_in_with_form(invitee, password: NEW_PASSWORD)
    get memberships_path
    assert_response :success
  end

  test 'an invitation link stops working after Devise.reset_password_within' do
    invitee = create_user(role: 'viewer', email: 'newcomer@example.com', invitation_pending: true)
    invitee.send_invitation
    token = token_from_last_email

    travel Devise.reset_password_within + 1.minute
    put user_password_path, params: { user: { reset_password_token: token, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD } }

    assert_includes response.body, 'has expired', 'The invitation email promises the link expires; it shares the reset token and its expiry'
    assert_not invitee.reload.valid_password?(NEW_PASSWORD)
  end

  test 'an invitation link still works just before it expires' do
    invitee = create_user(role: 'viewer', email: 'newcomer@example.com', invitation_pending: true)
    invitee.send_invitation
    token = token_from_last_email

    travel Devise.reset_password_within - 1.minute
    put user_password_path, params: { user: { reset_password_token: token, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD } }

    assert_redirected_to root_path
    assert invitee.reload.valid_password?(NEW_PASSWORD)
  end

  private

  def sign_in_with_form(user, password: Factories::DEFAULT_PASSWORD, session: self)
    session.post user_session_path, params: { user: { email: user.email, password: password } }
    session.assert_redirected_to root_path, "#{user.email} should be able to sign in with the form"
  end

  def assert_not_signed_in
    get memberships_path
    assert_redirected_to new_user_session_path, 'The user should not be signed in'
  end

  def token_from_last_email
    body = ActionMailer::Base.deliveries.last.body.encoded
    token = body[/reset_password_token=([^"&\s]+)/, 1]
    assert token, "The email should contain a password link with a reset_password_token:\n#{body}"
    CGI.unescape(token)
  end
end
