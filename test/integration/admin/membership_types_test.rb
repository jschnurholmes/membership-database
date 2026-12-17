require 'test_helper'

class Admin::MembershipTypesTest < ActionDispatch::IntegrationTest
  setup { sign_in create_user(role: 'admin') }

  def row_for(name)
    css_select('tbody tr').find { |row| row.css('td').first.text.include?(name) } || flunk("no row for #{name}")
  end

  test "the list shows each type's cost and how many memberships use it, including deleted types" do
    family = create_membership_type(name: 'Family', cost: 45)
    retired = create_membership_type(name: 'Retired', cost: 20)
    create_membership(membership_type: family)
    create_membership(membership_type: family)
    create_membership(membership_type: retired)
    retired.discard

    get admin_membership_types_path

    assert_response :success
    assert_equal ['Family', '$45.00', '2'], row_for('Family').css('td')[0..2].map { |c| c.text.strip }
    deleted = row_for('Retired')
    assert_includes deleted.text, 'Deleted'
    assert_equal '1', deleted.css('td')[2].text.strip
  end

  test "deleted types show Restore instead of Edit and Delete" do
    create_membership_type(name: 'Retired').discard
    create_membership_type(name: 'Family')

    get admin_membership_types_path

    deleted = row_for('Retired')
    assert_select deleted, 'a', text: 'Restore'
    assert_select deleted, 'a', text: 'Edit', count: 0
    assert_select row_for('Family'), 'a', text: 'Restore', count: 0
    assert_select row_for('Family'), 'a', text: 'Edit'
  end

  test "hide_deleted leaves deleted types out and keeps the box ticked" do
    create_membership_type(name: 'Retired').discard
    create_membership_type(name: 'Family')

    get admin_membership_types_path, params: { hide_deleted: '1' }

    names = css_select('tbody tr').map { |row| row.css('td').first.text }
    assert names.any? { |n| n.include?('Family') }
    assert names.none? { |n| n.include?('Retired') }, 'deleted types should be hidden when "Hide deleted" is checked'
    assert_select 'input#hide_deleted[checked]'
  end

  test "without hide_deleted deleted types are listed" do
    create_membership_type(name: 'Retired').discard

    get admin_membership_types_path

    assert_includes row_for('Retired').text, 'Deleted'
    assert_select 'input#hide_deleted[checked]', count: 0
  end

  test "creating a type" do
    post admin_membership_types_path, params: { membership_type: { name: ' Student ', cost: '15.50' } }

    assert_redirected_to admin_membership_types_path
    type = MembershipType.find_by!(name: 'Student')
    assert_equal BigDecimal('15.50'), type.cost
    assert_equal 'Membership type Student was created.', flash[:notice]
  end

  test "creating a type named like a deleted one points to restoring it" do
    create_membership_type(name: 'Family').discard

    assert_no_difference -> { MembershipType.with_discarded.count } do
      post admin_membership_types_path, params: { membership_type: { name: 'family', cost: '10' } }
    end

    assert_response :unprocessable_entity
    assert_select '.alert-danger li', text: 'Name matches the deleted type Family; restore it instead of adding a new one'
  end

  test "a negative cost is refused" do
    post admin_membership_types_path, params: { membership_type: { name: 'Odd', cost: '-5' } }

    assert_response :unprocessable_entity
    assert_select '.alert-danger li', text: /Cost/
  end

  test "updating a type" do
    type = create_membership_type(name: 'Family', cost: 40)

    patch admin_membership_type_path(type), params: { membership_type: { cost: '42' } }

    assert_redirected_to admin_membership_types_path
    assert_equal 42, type.reload.cost
  end

  test "deleting a type hides it but keeps the row and its memberships" do
    type = create_membership_type(name: 'Family')
    membership = create_membership(membership_type: type)

    delete admin_membership_type_path(type)

    assert_redirected_to admin_membership_types_path
    assert_equal 'Membership type Family was deleted.', flash[:notice]
    assert_nil MembershipType.find_by(id: type.id), 'a deleted type should drop out of the default scope'
    assert MembershipType.with_discarded.find(type.id).discarded?
    assert_equal type.id, membership.reload.membership_type_id
  end

  test "restoring a deleted type brings it back" do
    type = create_membership_type(name: 'Family')
    type.discard

    patch restore_admin_membership_type_path(type)

    assert_redirected_to admin_membership_types_path
    assert_equal 'Membership type Family was restored.', flash[:notice]
    assert MembershipType.exists?(type.id)
  end

  test "a deleted type cannot be edited" do
    type = create_membership_type(name: 'Family')
    type.discard

    get edit_admin_membership_type_path(type)

    assert_response :not_found
  end
end
