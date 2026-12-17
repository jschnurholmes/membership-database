require 'test_helper'

class Reports::IndexTest < ActionDispatch::IntegrationTest

  ALL_LABELS = ['Address List', 'Email List', 'Member Directory', 'Member List', 'Membership Cards'].freeze

  test "the index and the navigation list exactly the reports visible to the role" do
    ReportVisibility.create!(report_key: 'address_list', role: 'manager', visible: false)
    ReportVisibility.create!(report_key: 'email_list', role: 'viewer', visible: true)

    sign_in create_user(role: 'manager')
    get reports_path
    assert_response :success
    assert_equal ALL_LABELS - ['Address List'], index_links, 'A report hidden from managers should not be listed for them'
    assert_equal ALL_LABELS - ['Address List'], navigation_links,
                 'The Reports menu should match the index; check app/views/application/_navigation.html.haml'

    sign_in create_user(role: 'viewer')
    get reports_path
    assert_equal ['Email List'], index_links
    assert_equal ['Email List'], navigation_links
  end

  test "a role with no visible reports is told so" do
    sign_in create_user(role: 'viewer')
    get reports_path

    assert_response :success
    assert_empty index_links
    assert_empty navigation_links
    assert_includes response.body, 'No reports are available to your role.'
  end

  test "counts active people once each by membership type, grouping deleted types together" do
    periods = create_current_periods
    family = create_membership_type(name: 'Family')
    create_membership_type(name: 'Senior')
    old = create_membership_type(name: 'Old')
    gone = create_membership_type(name: 'Gone')
    alice = create_person(first_name: 'Alice')
    create_membership(members: [alice, create_person(first_name: 'Bob')], periods: [periods[:latest]])
    create_membership(members: [alice, create_person(first_name: 'Carol')], periods: [periods[:previous]], membership_type: family)
    create_membership(members: [create_person(first_name: 'Dave')], periods: [periods[:latest]], membership_type: old)
    create_membership(members: [create_person(first_name: 'Erin')], periods: [periods[:latest]], membership_type: gone)
    create_membership(members: [create_person(first_name: 'Frank')], periods: [periods[:expired]], membership_type: family)
    old.destroy
    gone.destroy

    sign_in create_user(role: 'manager')
    get reports_path

    assert_response :success
    assert_equal 'Members: 5', css_select('h4').first.text.strip
    assert_equal ['(deleted type):2', 'Family:1', 'Individual:2'], css_select('.membership-type').map { |line| line.text.strip }.sort,
                 'Expected a line per type with active people, none for empty types, and one line summing deleted types; ' \
                 'check app/views/reports/index.html.haml'
  end

  private

  def index_links
    css_select('ul.nav-pills a.nav-link').map { |link| link.text.strip }
  end

  def navigation_links
    css_select('.dropdown-menu a.dropdown-item[data-filters-url]').map { |link| link.text.strip }
  end
end
