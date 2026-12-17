require 'test_helper'

class MembershipRecordTest < ActiveSupport::TestCase
  test "a period's record keeps its members after people are added to or removed from the membership" do
    periods = create_current_periods
    ada = create_person
    grace = create_person
    membership = create_membership(members: [ada, grace], periods: [periods[:previous]])

    membership.members = [create_person]

    record = MembershipRecord.find_by!(membership: membership, membership_period: periods[:previous])
    assert_equal [ada.id, grace.id].sort, record.members.sort,
                 'The record of who belonged in a past period should not follow later member changes; ' \
                 'check MembershipRecord#update_serialized_members'
  end

  test "the members snapshot is stored as a JSON array of person ids" do
    periods = create_current_periods
    ada = create_person
    membership = create_membership(members: [ada], periods: [periods[:latest]])

    raw = MembershipRecord.connection.select_value(MembershipRecord.where(membership: membership).select(:members).to_sql)
    assert_equal [ada.id], JSON.parse(raw),
                 'Person.in_membership_periods reads members with JSON_TABLE, so it must be stored as a JSON array'
  end

  test "a membership with no members gets a record with no recorded members" do
    periods = create_current_periods
    membership = create_membership(periods: [periods[:latest]])

    record = membership.membership_records.sole
    assert_nil record.members
  end

  test "saving a record again after the members were all removed keeps the earlier snapshot" do
    periods = create_current_periods
    ada = create_person
    membership = create_membership(members: [ada], periods: [periods[:latest]])
    membership.members = []

    record = membership.membership_records.sole
    record.save!

    assert_equal [ada.id], record.reload.members,
                 'An empty membership should not erase the record of who belonged in the period'
  end
end
