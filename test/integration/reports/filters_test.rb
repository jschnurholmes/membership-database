require 'test_helper'

class Reports::FiltersTest < ActionDispatch::IntegrationTest

  REPORT_PATHS = {
    address_list:     %w[/reports/address_list.csv],
    email_list:       %w[/reports/email_list],
    member_directory: %w[/reports/member_directory.csv],
    member_list:      %w[/reports/member_list /reports/member_list.csv],
    membership_cards: %w[/reports/membership_cards]
  }.freeze

  setup do
    periods = create_current_periods
    @banned = create_tag(name: 'banned')
    create_tag(name: 'deceased')
    @alice = create_person(first_name: 'Alice', last_name: 'Zeller')
    @bob = create_person(first_name: 'Bob', last_name: 'Adams')
    @amy = create_person(first_name: 'Amy', last_name: 'Adams')
    @dora = create_person(first_name: 'Dora', last_name: 'Banned', tags: [@banned])
    create_membership(members: [@alice, @bob, @amy, @dora], periods: [periods[:latest]])
    @carol = create_person(first_name: 'Carol', last_name: 'Cole')
    create_membership(members: [@carol], periods: [periods[:expired]])
    @manager = create_user(role: 'manager')
  end

  test "unknown reports and reports without a members filter are not found" do
    sign_in @manager

    get report_filters_path(report: 'no_such_report')
    assert_response :not_found
    get report_filter_members_path(report: 'no_such_report')
    assert_response :not_found
    get report_filter_members_path(report: 'address_list')
    assert_response :not_found, 'Only reports with a members filter should list member options'
  end

  test "a report hidden from a role is forbidden through its page, its popup, and its member options" do
    REPORT_PATHS.each_key { |key| ReportVisibility.create!(report_key: key.to_s, role: 'manager', visible: false) }
    sign_in @manager

    REPORT_PATHS.each do |key, paths|
      get report_filters_path(report: key)
      assert_forbidden "The #{key} popup should be forbidden when Report Visibility hides it from managers"
      paths.each do |path|
        get path
        assert_forbidden "GET #{path} should be forbidden when Report Visibility hides it from managers"
        post path
        assert_forbidden "POST #{path} should be forbidden when Report Visibility hides it from managers"
      end
    end
    get report_filter_members_path(report: 'membership_cards')
    assert_forbidden
  end

  test "a report Report Visibility shows to viewers works for them" do
    ReportVisibility.create!(report_key: 'membership_cards', role: 'viewer', visible: true)
    sign_in create_user(role: 'viewer')

    get report_filters_path(report: 'membership_cards')
    assert_response :success
    get report_filter_members_path(report: 'membership_cards')
    assert_response :success
    post reports_membership_cards_path, params: { q: { tag_mode: 'include', active_on: '2026-06-15' } }
    assert_response :success
    get report_filters_path(report: 'email_list')
    assert_forbidden 'Granting one report to viewers should not grant the others'
  end

  test "member options apply the other filters but ignore the members already chosen" do
    sign_in @manager

    get report_filter_members_path(report: 'membership_cards'),
        params: { q: { tag_mode: 'exclude', tag_names: %w[banned], active_on: '2026-06-15', with_members: [@alice.id.to_s] } }

    assert_response :success
    assert_equal [[@amy.id.to_s, 'Adams, Amy'], [@bob.id.to_s, 'Adams, Bob'], [@alice.id.to_s, 'Zeller, Alice']],
                 member_options,
                 'Member options should list everyone passing the tag and date filters, by last then first name, ' \
                 'whatever is already checked; check member_filter_people in app/helpers/reports_helper.rb'
  end

  test "member options say so when no one matches" do
    sign_in @manager

    get report_filter_members_path(report: 'membership_cards'), params: { q: { tag_mode: 'include', tag_names: %w[deceased] } }

    assert_response :success
    assert_empty member_options
    assert_includes response.body, 'No members match the other filters.'
  end

  test "the popup prefills each report's defaults, dating Active On by the Eastern calendar" do
    sign_in @manager

    get report_filters_path(report: 'membership_cards')
    assert_response :success
    assert_equal '2026-06-15', css_select('input[name="q[active_on]"]').first['value'],
                 "It is already June 16 in UTC; Active On should default to the organization's date (Organization.today)"
    assert_equal [@amy, @bob, @dora, @alice].map { |person| person.id.to_s }, member_options.map(&:first),
                 'The member list should start with the people active today'

    get report_filters_path(report: 'email_list')
    assert_equal 'exclude', css_select('input[name="q[tag_mode]"][checked]').first['value']
    assert_equal %w[banned deceased], css_select('input[name="q[tag_names][]"][checked]').map { |box| box['value'] }.sort
  end

  test "every format button posts successfully with the popup's token, and a post without it is rejected" do
    sign_in @manager
    with_forgery_protection do
      REPORT_PATHS.each do |key, paths|
        get report_filters_path(report: key)
        assert_response :success
        token = css_select('#report-filter-form input[name="authenticity_token"]').first&.[]('value')
        assert token, "The #{key} popup should include an authenticity token"
        actions = css_select('button[formaction]').map { |button| button['formaction'] }
        assert_equal paths, actions, "The #{key} popup should have one button per format"

        actions.each do |action|
          post action, params: { authenticity_token: token, q: { tag_mode: 'exclude', active_on: '2026-06-15' } }
          assert_response :success,
                          "Posting the #{key} popup to #{action} with its token should succeed; the form must use the " \
                          'global token because each format button posts to a different path (_filter_modal_content.html.haml)'
        end
      end

      post reports_email_list_path, params: { q: { tag_mode: 'exclude' } }
      assert_response :unprocessable_entity, 'A report POST without an authenticity token should be rejected'
    end
  end

  private

  def member_options
    css_select('input[name="q[with_members][]"]').map do |box|
      [box['value'], css_select("label[for=\"#{box['id']}\"]").first.text.strip]
    end
  end

  def with_forgery_protection
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    yield
  ensure
    ActionController::Base.allow_forgery_protection = original
  end
end
