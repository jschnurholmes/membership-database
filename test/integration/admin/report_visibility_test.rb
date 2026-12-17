require 'test_helper'

class Admin::ReportVisibilityTest < ActionDispatch::IntegrationTest
  ROLES = User.roles.keys
  REPORT_KEYS = Reports::Definition.all.map { |report| report.key.to_s }

  setup { sign_in create_user(role: 'admin') }

  # Builds the body a browser sends: every form input in DOM order, with unchecked checkboxes left out.
  def form_body(checked:)
    get edit_admin_report_visibility_path
    pairs = css_select('form input').filter_map do |input|
      name = input['name']
      next unless name&.start_with?('visibility[')

      if input['type'] == 'checkbox'
        key, role = name.scan(/\[([^\]]+)\]/).flatten
        [name, input['value']] if checked.include?([key, role])
      else
        [name, input['value']]
      end
    end
    pairs.map { |name, value| "#{CGI.escape(name)}=#{CGI.escape(value)}" }.join('&')
  end

  def submit(body)
    patch admin_report_visibility_path, params: body, headers: { 'CONTENT_TYPE' => 'application/x-www-form-urlencoded' }
  end

  test "each checkbox follows a hidden 0 field with the same name" do
    get edit_admin_report_visibility_path

    inputs = css_select('form input[name^="visibility["]')
    assert_equal REPORT_KEYS.size * ROLES.size * 2, inputs.size
    inputs.each_slice(2) do |hidden, box|
      assert_equal ['hidden', '0'], [hidden['type'], hidden['value']]
      assert_equal ['checkbox', '1', hidden['name']], [box['type'], box['value'], box['name']],
                   'the unchecked fallback must come first so a ticked box overrides it (last value wins); see report_visibilities/edit.html.haml'
    end
  end

  test "with nothing saved only managers are ticked" do
    get edit_admin_report_visibility_path

    REPORT_KEYS.each do |key|
      ROLES.each do |role|
        box = css_select("#visibility-#{key}-#{role}").first
        assert_equal role == 'manager', box['checked'].present?, "#{key} for #{role} should #{'not ' unless role == 'manager'}default to visible"
      end
    end
    assert_select 'th .badge', text: 'Default', count: REPORT_KEYS.size
  end

  test "saving writes a row for every report and role, with ticked boxes true and unticked false" do
    body = form_body(checked: [['address_list', 'manager'], ['address_list', 'viewer'], ['member_list', 'admin']])
    submit(body)

    assert_redirected_to edit_admin_report_visibility_path
    assert_equal 'Report visibility was saved.', flash[:notice]
    assert_equal REPORT_KEYS.size * ROLES.size, ReportVisibility.count
    settings = ReportVisibility.settings
    assert_equal true, settings['address_list']['manager']
    assert_equal true, settings['address_list']['viewer']
    assert_equal false, settings['address_list']['admin']
    assert_equal true, settings['member_list']['admin']
    assert_equal false, settings['member_list']['manager'], 'an unticked box should save false, not fall back to the default'
    assert_equal false, settings['email_list']['viewer']
  end

  test "unticking a previously ticked box saves false" do
    submit(form_body(checked: [['address_list', 'viewer']]))
    assert Reports::Definition.find(:address_list).visible_to?('viewer')

    submit(form_body(checked: []))

    assert_not Reports::Definition.find(:address_list).visible_to?('viewer')
    assert_equal REPORT_KEYS.size * ROLES.size, ReportVisibility.count, 'saving again should update rows, not add duplicates'
  end

  test "the form shows saved settings and drops the Default badge" do
    submit(form_body(checked: [['address_list', 'viewer']]))

    get edit_admin_report_visibility_path

    assert_select '#visibility-address_list-viewer[checked]'
    assert_select '#visibility-address_list-manager[checked]', count: 0
    assert_select 'th .badge', text: 'Default', count: 0
  end
end
