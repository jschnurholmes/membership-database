require 'test_helper'

class Admin::MembershipPeriodsTest < ActionDispatch::IntegrationTest
  setup { sign_in create_user(role: 'admin') }

  def row_for(period)
    css_select('tbody tr').find { |row| row.text.include?(period.to_s.split(' - ').first) && row.text.include?(period.to_s.split(' - ').last) } ||
      flunk("no row for #{period}")
  end

  test "the list marks the latest period and shows record counts, with Delete only for unused periods" do
    periods = create_current_periods
    create_membership(periods: [periods[:previous]])
    create_membership(periods: [periods[:previous]])

    get admin_membership_periods_path
    assert_response :success

    latest_row = row_for(periods[:latest])
    assert_includes latest_row.text, 'Latest'
    assert_select latest_row, 'a[data-method=delete]', count: 1
    assert_not_includes row_for(periods[:previous]).text, 'Latest'

    used = row_for(periods[:previous])
    assert_includes used.text, 'In use'
    assert_select used, 'a[data-method=delete]', count: 0
    assert_select 'tbody tr:first-child', text: /#{Regexp.escape(periods[:latest].to_s.split(' - ').last)}/, count: 1
  end

  test "creating a period" do
    post admin_membership_periods_path, params: { membership_period: { effective_date: '2027-05-01', expiration_date: '2028-08-31' } }

    period = MembershipPeriod.find_by!(effective_date: '2027-05-01')
    assert_redirected_to admin_membership_periods_path
    assert_equal "Membership period #{period} was created.", flash[:notice]
  end

  test "an expiration date before the effective date is refused with a message" do
    assert_no_difference -> { MembershipPeriod.count } do
      post admin_membership_periods_path, params: { membership_period: { effective_date: '2027-05-01', expiration_date: '2027-04-01' } }
    end

    assert_response :unprocessable_entity
    assert_select '.alert-danger li', text: 'Expiration date must be after the effective date'
  end

  test "a duplicate period is refused and names the existing one" do
    existing = create_period('2026-05-01', '2027-08-31')

    post admin_membership_periods_path, params: { membership_period: { effective_date: '2026-05-01', expiration_date: '2027-08-31' } }

    assert_response :unprocessable_entity
    assert_select '.alert-danger li', text: /match an existing membership period \(#{Regexp.escape(existing.to_s)}\)/
  end

  test "updating a period's dates" do
    period = create_period('2026-05-01', '2027-08-31')

    patch admin_membership_period_path(period), params: { membership_period: { expiration_date: '2027-09-30' } }

    assert_redirected_to admin_membership_periods_path
    assert_equal Date.new(2027, 9, 30), period.reload.expiration_date
  end

  test "editing an expired period warns about its history and asks for confirmation on save" do
    expired = create_period('2024-05-01', '2025-08-31')
    create_membership(periods: [expired])

    get edit_admin_membership_period_path(expired)

    assert_select '.alert-warning', text: /This period ended on .*It's part of the membership history of 1 membership, so changing its dates changes their history\./m
    assert_select 'input[type=submit][data-confirm]'
  end

  test "editing a current period shows no warning or confirmation" do
    get edit_admin_membership_period_path(create_period('2026-05-01', '2027-08-31'))

    assert_select '.alert-warning', count: 0
    assert_select 'input[type=submit][data-confirm]', count: 0
  end

  test "deleting an unused period" do
    period = create_period('2026-05-01', '2027-08-31')

    delete admin_membership_period_path(period)

    assert_redirected_to admin_membership_periods_path
    assert_not MembershipPeriod.exists?(period.id)
  end

  test "deleting a period with membership records is refused" do
    period = create_period('2026-05-01', '2027-08-31')
    create_membership(periods: [period])

    delete admin_membership_period_path(period)

    assert_redirected_to admin_membership_periods_path
    assert flash[:alert].present?, 'the admin should be told why the period was not deleted'
    assert MembershipPeriod.exists?(period.id)
  end
end
