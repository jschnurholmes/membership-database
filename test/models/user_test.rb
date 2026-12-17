require 'test_helper'
require 'minitest/mock'

class UserTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  test 'a user needs an email address' do
    user = User.new(email: '', password: Factories::DEFAULT_PASSWORD, role: 'viewer')

    assert_not user.valid?
    assert_includes user.errors[:email], "can't be blank"
  end

  test 'a malformed email address is rejected' do
    user = User.new(email: 'not-an-email', password: Factories::DEFAULT_PASSWORD, role: 'viewer')

    assert_not user.valid?
    assert_includes user.errors[:email], 'is invalid', 'User email should be checked against Devise.email_regexp; see app/models/user.rb'
  end

  test 'two undeleted users cannot share an email address, whatever its case or surrounding spaces' do
    create_user(email: 'ada@example.com')
    duplicate = User.new(email: '  ADA@Example.com ', password: Factories::DEFAULT_PASSWORD, role: 'viewer')

    assert_not duplicate.valid?, 'A second user with an existing email should be rejected; check the email uniqueness validation in app/models/user.rb'
    assert_includes duplicate.errors[:email], 'has already been taken'
  end

  test "a deleted user's email address can be used for a new user" do
    create_user(email: 'ada@example.com').discard

    replacement = User.new(email: 'ada@example.com', password: Factories::DEFAULT_PASSWORD, role: 'viewer')

    assert replacement.valid?, "Deleting a user should free their email; the uniqueness check should only consider undeleted users. Errors: #{replacement.errors.full_messages}"
    assert replacement.save(validate: false), 'The undeleted_email unique index should ignore deleted users'
  end

  test 'the database refuses two undeleted users with the same email even when validations are skipped' do
    create_user(email: 'ada@example.com')
    duplicate = User.new(email: 'ada@example.com', password: Factories::DEFAULT_PASSWORD, role: 'viewer')

    assert_raises(ActiveRecord::RecordNotUnique, 'The index_users_on_undeleted_email unique index in db/schema.rb should block duplicate undeleted emails') do
      duplicate.save(validate: false)
    end
  end

  test 'restoring a deleted user whose email was reused is refused by the database' do
    deleted = create_user(email: 'ada@example.com')
    deleted.discard
    create_user(email: 'ada@example.com')

    assert_raises(ActiveRecord::RecordNotUnique) { deleted.undiscard }
  end

  test 'passwords must be 8 to 128 characters' do
    { 7 => false, 8 => true, 128 => true, 129 => false }.each do |length, valid|
      user = User.new(email: "len#{length}@example.com", password: 'a' * length, role: 'viewer')

      assert_equal valid, user.valid?, "A #{length}-character password should be #{valid ? 'accepted' : 'rejected'} (Devise.password_length is 8..128)"
    end
  end

  test 'the only active admin cannot be demoted' do
    admin = create_user(role: 'admin')

    assert_not admin.update(role: 'manager'), 'Demoting the last active admin would leave nobody able to manage users; see keeps_an_admin in app/models/user.rb'
    assert_equal ["#{admin.email} is the only active admin, so they can't be demoted or deactivated"], admin.errors[:base]
    assert_equal 'admin', admin.reload.role
  end

  test 'the only active admin cannot be deactivated' do
    admin = create_user(role: 'admin')

    assert_not admin.update(deactivated_at: Time.current)
    assert_includes admin.errors[:base], "#{admin.email} is the only active admin, so they can't be demoted or deactivated"
    assert_nil admin.reload.deactivated_at
  end

  test 'an admin can be demoted or deactivated while another active admin remains' do
    demoted = create_user(role: 'admin')
    deactivated = create_user(role: 'admin')
    create_user(role: 'admin')

    assert demoted.update(role: 'manager'), demoted.errors.full_messages.to_sentence
    assert deactivated.update(deactivated_at: Time.current), deactivated.errors.full_messages.to_sentence
  end

  test 'deactivated and deleted admins do not count as the remaining admin' do
    admin = create_user(role: 'admin')
    create_user(role: 'admin', deactivated_at: 1.day.ago)
    create_user(role: 'admin').discard

    assert_not admin.update(role: 'viewer'), 'Only active, undeleted admins can keep the app manageable; see keeps_an_admin in app/models/user.rb'
  end

  test 'changing the email of the only admin is still allowed' do
    admin = create_user(role: 'admin')

    assert admin.update(email: 'new-admin@example.com'), admin.errors.full_messages.to_sentence
  end

  test 'send_invitation mails the invitation and clears invitation_pending' do
    user = create_user(role: 'viewer', invitation_pending: true)

    assert_emails 1 do
      assert user.send_invitation
    end
    assert_not user.reload.invitation_pending?, 'A sent invitation should clear the Not sent badge'
    assert_equal 'Your CD*NY Membership Database account', ActionMailer::Base.deliveries.last.subject
  end

  test 'a failed invitation email returns false, is logged, and leaves the invitation pending' do
    user = create_user(role: 'viewer')
    logged = []
    failing = ->(*) { raise Net::SMTPFatalError.new('554 relay refused') }

    result = Devise.mailer.stub(:reset_password_instructions, failing) do
      Rails.logger.stub(:error, ->(message) { logged << message }) { user.send_invitation }
    end

    assert_equal false, result, 'UsersController relies on false to show the could-not-send alert'
    assert user.reload.invitation_pending?, 'An unsent invitation should stay marked Not sent so it can be resent'
    assert_equal 1, logged.size
    assert_match(/Invitation email to #{Regexp.escape(user.email)} failed: Net::SMTPFatalError/, logged.first)
  end
end
