require 'test_helper'

class NavigationTest < ActionDispatch::IntegrationTest
  ADMIN_LINKS = ['Membership Periods', 'Membership Types', 'Tags', 'Users', 'Report Visibility',
                 'Address Types', 'Email Types', 'Mailing Preferences', 'Phone Types', 'States'].freeze

  EXPECTED_ADMIN_LINKS = {
    'viewer'  => [],
    'manager' => ['Membership Periods', 'Membership Types', 'Users', 'Report Visibility'],
    'admin'   => ADMIN_LINKS
  }.freeze

  EXPECTED_ADMIN_LINKS.each do |role, expected|
    test "the navigation shows a #{role} only the admin pages their role can open" do
      sign_in create_user(role: role)

      get memberships_path

      shown = css_select('#navbarNav .dropdown-menu a.dropdown-item').map { |link| link.text.strip } & ADMIN_LINKS
      assert_equal expected.sort, shown.sort,
                   "The Admin menu for a #{role} should list exactly the pages their policies allow; check the policy checks in app/views/application/_navigation.html.haml"
      assert_select '#adminDropdown', { count: expected.empty? ? 0 : 1 }, "A #{role} should #{expected.empty? ? 'not ' : ''}see the Admin menu"
    end
  end
end
