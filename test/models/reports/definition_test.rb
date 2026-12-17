require 'test_helper'

class Reports::DefinitionTest < ActiveSupport::TestCase
  ALL_KEYS = %i[address_list email_list member_directory member_list membership_cards].freeze

  test "without saved settings every report is visible to managers only" do
    assert_equal ALL_KEYS, Reports::Definition.visible_to('manager').map(&:key),
                 'Managers should see every report by default; check DEFAULT_VISIBLE_ROLES in app/models/reports/definition.rb'
    assert_empty Reports::Definition.visible_to('viewer'), 'Viewers should see no reports until Report Visibility grants them'
    assert_empty Reports::Definition.visible_to('admin'), 'Admins should see no reports until Report Visibility grants them'
    assert_empty Reports::Definition.visible_to(nil), 'A signed-out visitor has no role and should see no reports'
  end

  test "a saved setting overrides the default for that report and role only" do
    ReportVisibility.create!(report_key: 'email_list', role: 'viewer', visible: true)
    ReportVisibility.create!(report_key: 'address_list', role: 'manager', visible: false)

    assert_equal %i[email_list], Reports::Definition.visible_to('viewer').map(&:key),
                 'A saved visible setting should show that report to viewers; check Definition#visible_to?'
    assert_equal ALL_KEYS - %i[address_list], Reports::Definition.visible_to('manager').map(&:key),
                 'A saved hidden setting should hide only that report from managers'
    assert_empty Reports::Definition.visible_to('admin'), 'Settings for other roles should not change what admins see'
    assert Reports::Definition.find(:email_list).visible_to?('manager'),
           'A setting saved for viewers should leave the email list at its manager default'
  end

  test "finding an unknown report raises instead of returning a report" do
    error = assert_raises(ArgumentError) { Reports::Definition.find(:no_such_report) }
    assert_match 'no_such_report', error.message
  end
end
