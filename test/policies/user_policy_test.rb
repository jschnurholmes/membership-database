require 'test_helper'

class UserPolicyTest < ActiveSupport::TestCase
  setup do
    @admin   = create_user(role: 'admin')
    @manager = create_user(role: 'manager')
    @viewer  = create_user(role: 'viewer')
  end

  def policy(user, record)
    UserPolicy.new(user, record)
  end

  test 'managers can edit managers and viewers but not admins' do
    other_manager = create_user(role: 'manager')

    assert policy(@manager, other_manager).update?
    assert policy(@manager, @viewer).update?
    assert_not policy(@manager, @admin).update?, 'A manager editing an admin could demote them or take over their email; see UserPolicy#update?'
    assert_not policy(@manager, @admin).edit?
  end

  test 'admins can edit anyone, and viewers and signed-out visitors can edit nobody' do
    assert policy(@admin, create_user(role: 'admin')).update?
    assert policy(@admin, @manager).update?
    assert_not policy(@viewer, create_user(role: 'viewer')).update?
    assert_not policy(nil, @viewer).update?
  end

  test 'assignable roles: admins grant any role, managers grant only manager and viewer' do
    assert_equal %w[admin manager viewer], policy(@admin, User.new).assignable_roles.sort
    assert_equal %w[manager viewer], policy(@manager, User.new).assignable_roles.sort, 'Managers must not be able to create admins'
    assert_equal %w[manager viewer], policy(@manager, @viewer).assignable_roles.sort
    assert_empty policy(@viewer, User.new).assignable_roles
    assert_empty policy(nil, User.new).assignable_roles
  end

  test "nobody can change their own role, and managers can't change an admin's" do
    assert_empty policy(@admin, @admin).assignable_roles, 'An admin demoting themselves could lock everyone out of user management'
    assert_empty policy(@manager, @manager).assignable_roles, 'A manager must not promote themselves'
    assert_empty policy(@manager, @admin).assignable_roles
  end

  test 'only admins set passwords, and never their own here' do
    assert policy(@admin, @manager).set_password?
    assert policy(@admin, create_user(role: 'admin')).set_password?
    assert_not policy(@admin, @admin).set_password?, 'Admins change their own password on Change password, which checks the current one'
    assert_not policy(@manager, @viewer).set_password?, 'A manager setting passwords could sign in as anyone they manage'
    assert_not policy(@viewer, @manager).set_password?
    assert_not policy(nil, @viewer).set_password?
  end

  test 'only admins delete users, only deactivated ones, and never themselves' do
    deactivated = create_user(role: 'viewer', deactivated_at: 1.day.ago)

    assert policy(@admin, deactivated).destroy?
    assert_not policy(@admin, @viewer).destroy?, 'Users must be deactivated before deletion; see UserPolicy#destroy?'
    assert_not policy(@manager, deactivated).destroy?
    assert_not policy(@viewer, deactivated).destroy?
  end

  test 'resending an invitation needs a pending invitation on an active user the actor can edit' do
    pending = create_user(role: 'viewer', invitation_pending: true)
    pending_admin = create_user(role: 'admin', invitation_pending: true)
    pending_deactivated = create_user(role: 'viewer', invitation_pending: true, deactivated_at: 1.day.ago)

    assert policy(@manager, pending).resend_invitation?
    assert_not policy(@manager, @viewer).resend_invitation?, 'Resending to someone who already has a password would let anyone with the link reset it'
    assert_not policy(@manager, pending_deactivated).resend_invitation?
    assert_not policy(@manager, pending_admin).resend_invitation?
    assert policy(@admin, pending_admin).resend_invitation?
  end

  test 'deactivating needs edit rights on an active user other than yourself; reactivating needs a deactivated one' do
    deactivated = create_user(role: 'viewer', deactivated_at: 1.day.ago)

    assert policy(@manager, @viewer).deactivate?
    assert_not policy(@manager, @manager).deactivate?, 'Deactivating yourself would sign you out with nobody to undo it'
    assert_not policy(@manager, @admin).deactivate?
    assert_not policy(@manager, deactivated).deactivate?
    assert policy(@manager, deactivated).reactivate?
    assert_not policy(@manager, @viewer).reactivate?
  end
end
