require 'test_helper'
require 'minitest/mock'

module Admin
  class UsersTest < ActionDispatch::IntegrationTest

    setup do
      @admin   = create_user(role: 'admin')
      @manager = create_user(role: 'manager')
    end

    test 'an admin can invite an admin' do
      sign_in @admin

      assert_emails 1 do
        post admin_users_path, params: { user: { email: 'new-admin@example.com', role: 'admin' } }
      end

      assert_redirected_to admin_users_path
      invited = User.find_by(email: 'new-admin@example.com')
      assert_equal 'admin', invited&.role
      assert_equal "new-admin@example.com was invited as a admin. They'll get an email with a link to choose a password.", flash[:notice]
    end

    test 'a manager can invite a manager or a viewer' do
      sign_in @manager

      post admin_users_path, params: { user: { email: 'new-manager@example.com', role: 'manager' } }
      post admin_users_path, params: { user: { email: 'new-viewer@example.com', role: 'viewer' } }

      assert_equal({ 'new-manager@example.com' => 'manager', 'new-viewer@example.com' => 'viewer' },
                   User.where(email: %w[new-manager@example.com new-viewer@example.com]).pluck(:email, :role).to_h)
    end

    test 'a manager trying to invite an admin is forbidden and no user is created' do
      sign_in @manager

      assert_no_difference -> { User.count } do
        assert_no_emails do
          post admin_users_path, params: { user: { email: 'sneaky@example.com', role: 'admin' } }
        end
      end

      assert_forbidden 'A manager must not be able to create an admin; see assign_checked_attributes in Admin::UsersController'
    end

    test 'an invitation with an invalid email shows the errors' do
      sign_in @admin

      assert_no_difference -> { User.count } do
        post admin_users_path, params: { user: { email: 'not-an-email', role: 'viewer' } }
      end

      assert_response :unprocessable_entity
      assert_includes response.body, 'Email is invalid'
    end

    test 'when the invitation email fails, the user is still created and the alert explains what to do' do
      sign_in @admin

      with_failing_mailer do
        post admin_users_path, params: { user: { email: 'unlucky@example.com', role: 'viewer' } }
      end

      assert_redirected_to admin_users_path
      assert User.find_by(email: 'unlucky@example.com').invitation_pending?, 'The Not sent badge should show for the unsent invitation'
      assert_equal "unlucky@example.com was created, but the invitation email couldn't be sent. " \
                   'Use Resend invitation to try again, or set their password directly.', flash[:alert]
    end

    test "a manager's failed invitation alert doesn't suggest setting a password, which only admins can do" do
      sign_in @manager

      with_failing_mailer do
        post admin_users_path, params: { user: { email: 'unlucky@example.com', role: 'viewer' } }
      end

      assert_equal "unlucky@example.com was created, but the invitation email couldn't be sent. Use Resend invitation to try again.", flash[:alert]
    end

    test "an admin can change a user's email and role" do
      viewer = create_user(role: 'viewer')
      sign_in @admin

      patch admin_user_path(viewer), params: { user: { email: 'renamed@example.com', role: 'admin' } }

      assert_redirected_to admin_users_path
      assert_equal %w[renamed@example.com admin], viewer.reload.values_at(:email, :role)
    end

    test 'a manager trying to promote a viewer to admin is forbidden and nothing changes' do
      viewer = create_user(role: 'viewer', email: 'viewer@example.com')
      sign_in @manager

      patch admin_user_path(viewer), params: { user: { email: 'changed@example.com', role: 'admin' } }

      assert_forbidden
      assert_equal %w[viewer@example.com viewer], viewer.reload.values_at(:email, :role)
    end

    test 'a manager cannot edit an admin' do
      sign_in @manager

      get edit_admin_user_path(@admin)
      assert_forbidden
      patch admin_user_path(@admin), params: { user: { email: 'taken-over@example.com' } }
      assert_forbidden
      assert_not_equal 'taken-over@example.com', @admin.reload.email
    end

    test 'nobody can change their own role' do
      create_user(role: 'admin')
      sign_in @admin

      patch admin_user_path(@admin), params: { user: { email: @admin.email, role: 'viewer' } }
      assert_forbidden
      assert_equal 'admin', @admin.reload.role

      sign_in @manager
      patch admin_user_path(@manager), params: { user: { email: @manager.email, role: 'admin' } }
      assert_forbidden 'A manager must not promote themselves'
      assert_equal 'manager', @manager.reload.role
    end

    test 'you can change your own email without touching your role' do
      sign_in @manager

      patch admin_user_path(@manager), params: { user: { email: 'me-now@example.com', role: 'manager' } }

      assert_redirected_to admin_users_path
      assert_equal 'me-now@example.com', @manager.reload.email
    end

    test 'an update to an email already in use shows the error' do
      viewer = create_user(role: 'viewer')
      sign_in @admin

      patch admin_user_path(viewer), params: { user: { email: @manager.email } }

      assert_response :unprocessable_entity
      assert_includes response.body, 'Email has already been taken'
    end

    test 'deactivating a user blocks their sign-in, and reactivating restores it' do
      viewer = create_user(role: 'viewer')
      sign_in @manager

      patch deactivate_admin_user_path(viewer)
      assert_redirected_to admin_users_path
      assert_equal "#{viewer.email} was deactivated and can no longer sign in.", flash[:notice]
      assert viewer.reload.deactivated?

      patch reactivate_admin_user_path(viewer)
      assert_equal "#{viewer.email} was reactivated and can sign in again.", flash[:notice]
      assert_not viewer.reload.deactivated?
    end

    test 'you cannot deactivate yourself' do
      sign_in @admin

      patch deactivate_admin_user_path(@admin)

      assert_forbidden
      assert_not @admin.reload.deactivated?
    end

    test 'an admin can delete a deactivated user, freeing their email' do
      viewer = create_user(role: 'viewer', email: 'leaving@example.com', deactivated_at: 1.day.ago)
      sign_in @admin

      delete admin_user_path(viewer)

      assert_redirected_to admin_users_path
      assert_equal 'leaving@example.com was deleted. Their email address can now be used for a new user.', flash[:notice]
      assert User.with_discarded.find(viewer.id).discarded?, 'Users are soft-deleted'
      post admin_users_path, params: { user: { email: 'leaving@example.com', role: 'viewer' } }
      assert_redirected_to admin_users_path
      assert User.exists?(email: 'leaving@example.com')
    end

    test 'an active user cannot be deleted, and a manager cannot delete anyone' do
      active = create_user(role: 'viewer')
      deactivated = create_user(role: 'viewer', deactivated_at: 1.day.ago)

      sign_in @admin
      delete admin_user_path(active)
      assert_forbidden 'Users must be deactivated before they can be deleted'

      sign_in @manager
      delete admin_user_path(deactivated)
      assert_forbidden

      assert_equal 0, User.with_discarded.where.not(discarded_at: nil).count
    end

    test 'resending a pending invitation emails a fresh link' do
      pending = create_user(role: 'viewer', invitation_pending: true)
      sign_in @manager

      assert_emails 1 do
        post resend_invitation_admin_user_path(pending)
      end

      assert_equal "The invitation was sent to #{pending.email}.", flash[:notice]
      assert_not pending.reload.invitation_pending?
    end

    test 'resending fails with an alert when the email cannot be sent' do
      pending = create_user(role: 'viewer', invitation_pending: true)
      sign_in @admin

      with_failing_mailer { post resend_invitation_admin_user_path(pending) }

      assert_equal "The invitation email to #{pending.email} couldn't be sent. Use Resend invitation to try again, or set their password directly.", flash[:alert]
      assert pending.reload.invitation_pending?
    end

    test 'an invitation cannot be resent to a user who has one already, or who is deactivated' do
      sent = create_user(role: 'viewer', invitation_pending: false)
      deactivated = create_user(role: 'viewer', invitation_pending: true, deactivated_at: 1.day.ago)
      sign_in @admin

      assert_no_emails do
        post resend_invitation_admin_user_path(sent)
        assert_forbidden 'Resending to a user with a password would mail out a working reset link nobody asked for'
        post resend_invitation_admin_user_path(deactivated)
        assert_forbidden
      end
    end

    test 'the users list offers each action only where the policy allows it' do
      pending = create_user(role: 'viewer', invitation_pending: true)
      deactivated = create_user(role: 'viewer', deactivated_at: 1.day.ago)
      sign_in @manager

      get admin_users_path

      assert_response :success
      assert_select "a[href='#{edit_admin_user_path(@admin)}']", 0, 'Managers should not see Edit for admins'
      assert_select "a[href='#{edit_admin_user_path(pending)}']", 1
      assert_select "form[action='#{resend_invitation_admin_user_path(pending)}']", 1
      assert_select "form[action='#{reactivate_admin_user_path(deactivated)}']", 1
      assert_select "form[action='#{deactivate_admin_user_path(@manager)}']", 0, 'Nobody should be offered Deactivate on themselves'
      assert_select "a[href='#{edit_admin_user_password_path(pending)}']", 0, 'Only admins set passwords'
      assert_select "form[action='#{admin_user_path(deactivated)}']", 0, 'Only admins delete users'
    end

    test 'the invite form offers managers only the manager and viewer roles' do
      sign_in @manager

      get new_admin_user_path

      assert_select 'select[name="user[role]"] option[value]:not([value=""])' do |options|
        assert_equal %w[manager viewer], options.map { |option| option['value'] }.sort
      end
    end

    private

    def with_failing_mailer(&block)
      failing = ->(*) { raise Net::SMTPFatalError.new('554 relay refused') }
      Devise.mailer.stub(:reset_password_instructions, failing) do
        Rails.logger.stub(:error, nil, &block)
      end
    end
  end
end
