require 'test_helper'

class MembershipPeriodTest < ActiveSupport::TestCase
  test "both dates are required" do
    period = MembershipPeriod.new
    assert_not period.valid?
    assert_includes period.errors[:effective_date], "can't be blank"
    assert_includes period.errors[:expiration_date], "can't be blank"
  end

  test "the expiration date must come after the effective date" do
    same_day = MembershipPeriod.new(effective_date: '2026-05-01', expiration_date: '2026-05-01')
    before = MembershipPeriod.new(effective_date: '2026-05-01', expiration_date: '2026-04-30')

    [same_day, before].each do |period|
      assert_not period.valid?
      assert_includes period.errors[:expiration_date], 'must be after the effective date'
    end
    assert MembershipPeriod.new(effective_date: '2026-05-01', expiration_date: '2026-05-02').valid?
  end

  test "a period with the same dates as an existing one is rejected and names the existing period" do
    existing = create_period('2026-05-01', '2027-08-31')
    duplicate = MembershipPeriod.new(effective_date: '2026-05-01', expiration_date: '2027-08-31')

    assert_not duplicate.valid?
    assert_includes duplicate.errors[:effective_date],
                    "and expiration date match an existing membership period (#{existing})"
  end

  test "periods that overlap without matching exactly are allowed" do
    create_period('2026-05-01', '2027-08-31')
    assert MembershipPeriod.new(effective_date: '2026-05-01', expiration_date: '2027-08-30').valid?
    assert MembershipPeriod.new(effective_date: '2026-05-02', expiration_date: '2027-08-31').valid?
  end

  test "a period is expired the day after its expiration date but not on it" do
    assert create_period('2025-05-01', '2026-06-14').expired?
    assert_not create_period('2025-05-02', '2026-06-15').expired?, 'a period that expires today is still current'
    assert_not create_period('2025-05-03', '2026-06-16').expired?
  end

  test "expired? uses the saved expiration date while an edit is pending" do
    expired = create_period('2025-05-01', '2026-06-14')
    expired.expiration_date = '2027-01-01'
    assert expired.expired?, 'extending an expired period in the form must still warn that it already ended'

    current = create_period('2025-05-02', '2026-12-31')
    current.expiration_date = '2026-01-01'
    assert_not current.expired?
  end

  test "an unsaved period is not expired" do
    assert_not MembershipPeriod.new(effective_date: '2020-01-01', expiration_date: '2020-12-31').expired?
  end

  test "latest is the period with the latest expiration date, whatever the creation order" do
    periods = create_current_periods
    create_period('2020-05-01', '2020-08-31')

    assert_equal periods[:latest], MembershipPeriod.latest
  end

  test "latest is nil when there are no periods" do
    assert_nil MembershipPeriod.latest
  end

  test "a period with membership records cannot be deleted" do
    period = create_period('2026-05-01', '2027-08-31')
    create_membership(periods: [period])

    assert_not period.destroy
    assert period.errors.any?
    assert MembershipPeriod.exists?(period.id)
  end

  test "a period without membership records can be deleted" do
    period = create_period('2026-05-01', '2027-08-31')
    assert period.destroy
    assert_not MembershipPeriod.exists?(period.id)
  end
end
