require 'test_helper'

class MembershipTest < ActiveSupport::TestCase
  test "active_on includes a membership on its period's first and last days and excludes it a day outside" do
    period = create_period('2026-01-01', '2026-06-30')
    membership = create_membership(periods: [period])

    assert_includes Membership.active_on(Date.new(2026, 1, 1)), membership,
                    'A membership should be active on its effective date; check the <= in Membership.active_on'
    assert_includes Membership.active_on(Date.new(2026, 6, 30)), membership,
                    'A membership should be active on its expiration date; check the >= in Membership.active_on'
    assert_not_includes Membership.active_on(Date.new(2025, 12, 31)), membership
    assert_not_includes Membership.active_on(Date.new(2026, 7, 1)), membership
  end

  test "active_on lists a membership once when two of its periods overlap the date" do
    periods = create_current_periods
    membership = create_membership(periods: [periods[:previous], periods[:latest]])

    assert_equal [membership.id], Membership.active_on(FixedClock::TODAY).ids,
                 'A membership covered by two overlapping periods should appear once; check Membership.active_on'
  end

  test "active_on excludes memberships whose periods have all expired and memberships with no period" do
    periods = create_current_periods
    expired = create_membership(periods: [periods[:expired]])
    no_period = create_membership

    active = Membership.active_on(FixedClock::TODAY)
    assert_not_includes active, expired
    assert_not_includes active, no_period
  end

  test "active_on excludes discarded memberships" do
    periods = create_current_periods
    membership = create_membership(periods: [periods[:latest]])
    membership.destroy

    assert_empty Membership.active_on(FixedClock::TODAY),
                 'A deleted membership should not count as active; check SoftDeletable and Membership.active_on'
  end

  test "renewing a membership adds the latest period and records now as the renewal date" do
    periods = create_current_periods
    membership = create_membership(periods: [periods[:previous]])

    assert membership.renew, "renew should succeed: #{membership.errors.full_messages.to_sentence}"

    membership.reload
    assert_equal [periods[:previous], periods[:latest]].map(&:id).sort, membership.membership_periods.ids.sort,
                 'Renewing should add MembershipPeriod.latest to the membership; check Membership#renew'
    assert_equal Time.current.to_i, membership.renewal_date.to_i,
                 'Renewing should set renewal_date to the time of renewal; check Membership#renew'
  end

  test "renewing writes the current members into the new period's record" do
    periods = create_current_periods
    ada = create_person
    grace = create_person
    membership = create_membership(members: [ada], periods: [periods[:previous]])
    membership.members << grace

    membership.renew

    record = membership.membership_records.find_by!(membership_period: periods[:latest])
    assert_equal [ada.id, grace.id].sort, record.members.sort,
                 'The new period should record who belonged to the membership at renewal; check MembershipRecord#update_serialized_members'
  end

  test "renewing a membership that already has the latest period is refused with a message" do
    periods = create_current_periods
    membership = create_membership(periods: [periods[:latest]])

    assert_equal false, membership.renew
    assert_includes membership.errors.full_messages, 'Membership periods already contains current period'
    assert_equal 1, membership.membership_records.count,
                 'A refused renewal should not add a second record for the same period'
  end

  test "renewing a membership whose type was deleted is refused and adds no period" do
    periods = create_current_periods
    type = create_membership_type(name: 'Family')
    membership = create_membership(membership_type: type, periods: [periods[:previous]])
    type.destroy
    membership = Membership.find(membership.id)

    assert_equal false, membership.renew
    assert_includes membership.errors.full_messages,
                    'Membership type Family has been deleted; choose an active type to renew'
    assert_equal [periods[:previous].id], membership.membership_periods.reload.ids,
                 'A membership with a deleted type should not be renewed into the latest period'
    assert_nil membership.reload.renewal_date
  end

  test "the latest period is the same whether periods are preloaded or queried" do
    periods = create_current_periods
    membership = create_membership(periods: [periods[:latest], periods[:expired], periods[:previous]])

    queried = Membership.find(membership.id)
    preloaded = Membership.includes(:membership_periods).find(membership.id)
    assert preloaded.membership_periods.loaded?

    assert_equal periods[:latest], queried.latest_membership_period,
                 'The latest period should be the one expiring last; check membership_periods.latest in app/models/membership.rb'
    assert_equal periods[:latest], preloaded.latest_membership_period,
                 'Preloaded periods should give the same latest period as the query; check the loaded? branch of membership_periods.latest'
  end

  test "effective and expiration dates come from the latest period and are nil without one" do
    periods = create_current_periods
    membership = create_membership(periods: [periods[:previous], periods[:latest]])

    assert_equal Date.new(2026, 5, 1), membership.effective_date
    assert_equal Date.new(2027, 8, 31), membership.expiration_date
    assert_nil create_membership.expiration_date
  end

  test "member names join each member's display name with an ampersand" do
    ada = create_person(first_name: 'Ada', last_name: 'Lovelace')
    grace = create_person(first_name: 'Grace', last_name: 'Hopper', preferred_name: 'Amazing Grace')
    membership = create_membership(members: [ada, grace])

    assert_equal ['Ada Lovelace', 'Amazing Grace'].sort, membership.member_names.split(' & ').sort,
                 'member_names should list each display name, separated by " & "'
    assert_equal 'Ada Lovelace', membership.member_names([ada])
  end

  test "address rows marked for removal are discarded even when their fields were cleared" do
    membership = create_membership
    address = create_address(membership)

    membership.update!(
      addresses_attributes: { '0' => { 'id' => address.id.to_s, 'line_1' => '', 'line_2' => '', 'city' => '', 'zip_code' => '', '_destroy' => '1' } }
    )

    assert Address.with_discarded.find(address.id).discarded?,
           'An address marked for removal should be discarded; check allow_destroy and reject_if on Membership addresses'
  end
end
