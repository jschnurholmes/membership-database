require 'test_helper'

class MembershipTypeTest < ActiveSupport::TestCase
  test "the name is stripped and required" do
    assert_equal 'Family', MembershipType.create!(name: '  Family ', cost: 40).name
    assert_not MembershipType.new(name: '  ', cost: 40).valid?
  end

  test "names are unique ignoring case" do
    create_membership_type(name: 'Family')

    duplicate = MembershipType.new(name: 'fAMILY', cost: 10)
    assert_not duplicate.valid?
    assert_equal ['is already used by another membership type'], duplicate.errors[:name]
  end

  test "a name clashing with a deleted type points to restoring it" do
    create_membership_type(name: 'Family').discard

    duplicate = MembershipType.new(name: 'family', cost: 10)
    assert_not duplicate.valid?, 'deleted types must still reserve their names; check name_not_taken uses with_discarded'
    assert_equal ['matches the deleted type Family; restore it instead of adding a new one'], duplicate.errors[:name]
  end

  test "a type can keep its own name when edited" do
    type = create_membership_type(name: 'Family', cost: 40)
    type.cost = 45
    assert type.valid?
  end

  test "cost is required and cannot be negative" do
    assert_includes MembershipType.new(name: 'A').tap(&:valid?).errors[:cost], "can't be blank"
    assert_not MembershipType.new(name: 'A', cost: -1).valid?
    assert MembershipType.new(name: 'A', cost: 0).valid?, 'a free membership type should be allowed'
  end

  test "deleted_in_use? is true only while a membership uses a deleted type" do
    type = create_membership_type(name: 'Family')
    create_membership(membership_type: type)
    assert_not MembershipType.deleted_in_use?

    type.discard
    assert MembershipType.deleted_in_use?, 'memberships still on a deleted type should be reported; renewal needs to pick a new type'
  end

  test "deleted_in_use? is false when the deleted type has no memberships" do
    create_membership_type(name: 'Family').discard
    assert_not MembershipType.deleted_in_use?
  end
end
