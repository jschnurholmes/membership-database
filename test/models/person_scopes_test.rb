require 'test_helper'

class PersonScopesTest < ActiveSupport::TestCase
  setup do
    @periods = create_current_periods
  end

  test "with_tags finds people with any of the tags, once each" do
    banned = create_tag(name: 'banned')
    deceased = create_tag(name: 'deceased')
    both = create_person(tag_ids: [banned.id, deceased.id])
    one = create_person(tag_ids: [deceased.id])
    other = create_person(tag_ids: [create_tag.id])
    create_person

    assert_equal [both.id, one.id].sort, Person.with_tags('banned', 'deceased').ids.sort
    assert_not_includes Person.with_tags(['banned']), other
  end

  test "without_tags includes people with no tags at all and people with only other tags" do
    banned = create_tag(name: 'banned')
    tagged = create_person(tag_ids: [banned.id])
    untagged = create_person
    other = create_person(tag_ids: [create_tag.id])

    assert_equal [untagged.id, other.id].sort, Person.without_tags('banned').ids.sort,
                 'Excluding a tag should keep people with no tags; check Person.without_tags'
    assert_not_includes Person.without_tags('banned'), tagged
  end

  test "with_membership_types matches the chosen types, and 'deleted' matches every deleted type" do
    family = create_membership_type(name: 'Family')
    student = create_membership_type(name: 'Student')
    retired = create_membership_type(name: 'Retired')
    family_member = create_person
    student_member = create_person
    retired_member = create_person
    create_membership(members: [family_member], membership_type: family)
    create_membership(members: [student_member], membership_type: student)
    create_membership(members: [retired_member], membership_type: retired)
    retired.destroy

    assert_equal [family_member.id], Person.with_membership_types(family.id.to_s).ids
    assert_equal [retired_member.id], Person.with_membership_types('deleted').ids,
                 "The 'deleted' filter value should match memberships of deleted types; check MembershipType.ids_for_filter"
    assert_equal [family_member.id, retired_member.id].sort, Person.with_membership_types(family.id.to_s, 'deleted').ids.sort
    assert_equal [retired_member.id], Membership.with_membership_types('deleted').flat_map(&:member_ids)
  end

  test "with_mailing_preferences matches people through their memberships" do
    email_only = create_mailing_preference
    post = create_mailing_preference
    emailed = create_person
    posted = create_person
    create_membership(members: [emailed], mailing_preference: email_only)
    posted_membership = create_membership(members: [posted], mailing_preference: post)

    assert_equal [emailed.id], Person.with_mailing_preferences(email_only.id.to_s).ids
    assert_equal [posted_membership.id], Membership.with_mailing_preferences(post.id.to_s).ids
  end

  test "with_members limits people to the chosen ids and memberships to those with a chosen member" do
    ada = create_person
    grace = create_person
    alan = create_person
    shared = create_membership(members: [ada, grace])
    create_membership(members: [alan])

    assert_equal [ada.id], Person.with_members(ada.id.to_s).ids
    assert_equal [shared.id], Membership.with_members(grace.id.to_s).ids
  end

  test "active_on finds people with an active membership and skips expired or deleted ones" do
    active = create_person
    expired = create_person
    deleted = create_person
    create_membership(members: [active], periods: [@periods[:latest]])
    create_membership(members: [expired], periods: [@periods[:expired]])
    create_membership(members: [deleted], periods: [@periods[:latest]]).destroy

    assert_equal [active.id], Person.active_on(FixedClock::TODAY).ids
  end

  test "in_membership_periods finds current members of a membership recorded in the period" do
    ada = create_person
    membership = create_membership(members: [ada], periods: [@periods[:previous]])
    MembershipRecord.where(membership: membership).update_all(members: nil)

    assert_equal [ada.id], Person.in_membership_periods(@periods[:previous].id.to_s).ids,
                 'Current members should qualify even without a snapshot; check the current half of Person.in_membership_periods'
    assert_empty Person.in_membership_periods(@periods[:latest].id.to_s)
  end

  test "in_membership_periods finds people recorded in the period after they left the membership" do
    ada = create_person
    grace = create_person
    membership = create_membership(members: [ada, grace], periods: [@periods[:expired]])
    membership.members = [grace]

    assert_equal [ada.id, grace.id].sort, Person.in_membership_periods(@periods[:expired].id.to_s).ids.sort,
                 'People recorded for a period should qualify after leaving the membership; ' \
                 'check the JSON_TABLE half of Person.in_membership_periods'
  end

  test "in_membership_periods matches any of several periods and lists each person once" do
    ada = create_person
    create_membership(members: [ada], periods: [@periods[:previous], @periods[:latest]])

    assert_equal [ada.id], Person.in_membership_periods(@periods[:previous].id.to_s, @periods[:latest].id.to_s).ids
  end

  test "membership-rooted filters include a membership when any one member qualifies" do
    banned = create_tag(name: 'banned')
    ada = create_person(tag_ids: [banned.id])
    grace = create_person
    mixed = create_membership(members: [ada, grace], periods: [@periods[:latest]])
    clean = create_membership(members: [create_person], periods: [@periods[:expired]])
    only_banned = create_membership(members: [create_person(tag_ids: [banned.id])])

    assert_equal [mixed.id, only_banned.id].sort, Membership.with_tags('banned').ids.sort
    assert_equal [mixed.id, clean.id].sort, Membership.without_tags('banned').ids.sort,
                 'A membership with one untagged member should pass without_tags; see the comment above Membership.without_tags'
    assert_equal [mixed.id], Membership.in_membership_periods(@periods[:latest].id.to_s).ids
    assert_equal [mixed.id], Membership.active_on(FixedClock::TODAY).ids
  end

  test "count_by_membership_type counts each active person once, under the membership that expires last" do
    family = create_membership_type(name: 'Family')
    student = create_membership_type(name: 'Student')
    ada = create_person
    grace = create_person
    create_membership(members: [ada], membership_type: student, periods: [@periods[:previous]])
    create_membership(members: [ada, grace], membership_type: family, periods: [@periods[:expired], @periods[:latest]])

    assert_equal({ family.id => 2 }, Person.count_by_membership_type,
                 'A person in two active memberships should be counted once, under the one expiring last; ' \
                 'check Person.count_by_membership_type')
  end

  test "count_by_membership_type breaks a tie in expiration by the newer membership" do
    family = create_membership_type(name: 'Family')
    student = create_membership_type(name: 'Student')
    ada = create_person
    first = create_membership(members: [ada], membership_type: family, periods: [@periods[:latest]])
    second = create_membership(members: [ada], membership_type: student, periods: [@periods[:latest]])
    assert_operator second.id, :>, first.id

    assert_equal({ student.id => 1 }, Person.count_by_membership_type)
  end

  test "count_by_membership_type ignores inactive people, deleted people, and deleted memberships" do
    family = create_membership_type(name: 'Family')
    student = create_membership_type(name: 'Student')
    ada = create_person
    create_membership(members: [ada], membership_type: family, periods: [@periods[:latest]])
    create_membership(members: [create_person], membership_type: student, periods: [@periods[:expired]])
    create_membership(members: [create_person], membership_type: student, periods: [@periods[:latest]]).destroy
    create_membership(members: [create_person.tap(&:destroy)], membership_type: student, periods: [@periods[:latest]])
    create_membership(members: [ada], membership_type: student, periods: [create_period('2027-05-01', '2028-08-31')]).destroy

    assert_equal({ family.id => 1 }, Person.count_by_membership_type,
                 'Only undeleted people in undeleted active memberships should be counted')
  end

  test "count_by_membership_type still counts memberships of a deleted type under that type's id" do
    retired = create_membership_type(name: 'Retired')
    create_membership(members: [create_person], membership_type: retired, periods: [@periods[:latest]])
    retired.destroy

    assert_equal({ retired.id => 1 }, Person.count_by_membership_type)
  end

  test "count_by_membership_type judges activity on the given date" do
    create_membership(members: [create_person], periods: [@periods[:expired]])

    assert_empty Person.count_by_membership_type
    assert_equal({ default_membership_type.id => 1 }, Person.count_by_membership_type(Date.new(2025, 1, 1)))
  end
end
