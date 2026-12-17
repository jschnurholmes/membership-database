require 'test_helper'

class SoftDeletableTest < ActiveSupport::TestCase
  test "destroying a person or membership keeps the row but hides it from ordinary queries" do
    person = create_person
    membership = create_membership

    person.destroy
    membership.destroy

    assert_nil Person.find_by(id: person.id), 'A deleted person should be hidden by the default scope in SoftDeletable'
    assert_nil Membership.find_by(id: membership.id)
    assert Person.with_discarded.find(person.id).discarded?,
           'Deleting a person should only discard them, so their history stays; check SoftDeletable#destroy'
    assert Membership.with_discarded.find(membership.id).discarded?
  end

  test "a membership's members skip deleted people and a person's memberships skip deleted memberships" do
    ada = create_person
    grace = create_person
    shared = create_membership(members: [ada, grace])
    gone = create_membership(members: [ada])

    grace.destroy
    gone.destroy

    assert_equal [ada.id], shared.reload.members.ids,
                 'Deleted people should not be listed as members; check the default scope in SoftDeletable'
    assert_equal [shared.id], ada.reload.memberships.ids,
                 'Deleted memberships should not be listed for a person; check the default scope in SoftDeletable'
  end
end
