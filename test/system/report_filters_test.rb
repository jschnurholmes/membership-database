require 'application_system_test_case'

class ReportFiltersTest < ApplicationSystemTestCase
  setup do
    @periods = create_current_periods
    @alpha = create_tag(name: 'alpha')
    @beta = create_tag(name: 'beta')
    @ada = create_active_person('Ada', 'Aardvark', tags: [@alpha])
    @bea = create_active_person('Bea', 'Badger', tags: [@beta])
    @cy = create_active_person('Cy', 'Cormorant')
    sign_in_as_manager
  end

  test "opening a report from the Reports page loads that report's own filters" do
    visit reports_path
    click_on 'Address List'

    within '#report-filter-modal' do
      assert_selector '.modal-title', text: 'Address List'
      assert_selector '#report-filter-form', wait: 10
      assert_text 'Mailing Preference'
      assert_no_text 'Active On'
    end

    close_filter_modal

    click_on 'Member List'
    within '#report-filter-modal' do
      assert_selector '.modal-title', text: 'Member List'
      assert_selector '#report-filter-form #active-on-filter', wait: 10
      assert_no_text 'Mailing Preference'
    end
  end

  test "a popup that cannot be loaded says so instead of spinning forever" do
    visit reports_path
    ReportVisibility.create!(report_key: 'member_list', role: 'manager', visible: false)

    click_on 'Member List'

    within '#report-filter-modal' do
      assert_text 'The filters for this report could not be loaded. Reload the page and try again.', wait: 10
      assert_no_selector '.spinner-border'
    end
  end

  test "the members list refreshes when a tag, the tag mode, or the active-on date changes" do
    open_membership_cards_filters

    assert_member_options 'Aardvark, Ada', 'Badger, Bea', 'Cormorant, Cy'

    check 'Alpha'
    assert_member_options 'Aardvark, Ada'

    find('label[for="tag-mode-exclude"]').click
    assert_member_options 'Badger, Bea', 'Cormorant, Cy'

    uncheck 'Alpha'
    assert_member_options 'Aardvark, Ada', 'Badger, Bea', 'Cormorant, Cy'

    fill_in 'Active On', with: Date.new(2020, 1, 1)
    assert_text 'No members match the other filters.'
    assert_no_selector '#member-filter-options input[type=checkbox]'
  end

  test "members checked before the list refreshes stay checked, and the hidden ones are announced" do
    open_membership_cards_filters

    check 'Aardvark, Ada'
    check 'Badger, Bea'
    assert_no_selector '#member-filter-hidden-notice:not([hidden])'

    check 'Alpha'
    assert_member_options 'Aardvark, Ada'
    assert_checked_field 'Aardvark, Ada'
    assert_selector '#member-filter-hidden-notice', exact_text: '1 selected member is hidden by the other filters and will still be included.'

    uncheck 'Alpha'
    assert_member_options 'Aardvark, Ada', 'Badger, Bea', 'Cormorant, Cy'
    assert_checked_field 'Aardvark, Ada'
    assert_checked_field 'Badger, Bea'
    assert_unchecked_field 'Cormorant, Cy'
    assert_no_selector '#member-filter-hidden-notice:not([hidden])'
  end

  test "a selected member hidden by the other filters is still included in the cards" do
    open_membership_cards_filters

    check 'Badger, Bea'
    check 'Alpha'
    assert_member_options 'Aardvark, Ada'
    assert_selector '#member-filter-hidden-notice', exact_text: '1 selected member is hidden by the other filters and will still be included.'
    check 'Aardvark, Ada'

    page.execute_script(<<~JS)
      document.addEventListener('submit', function(e) {
        e.preventDefault();
        window.submittedFilters = decodeURIComponent($(e.target).serialize());
      });
    JS
    within('#report-filter-modal') { click_on 'View' }
    assert page.evaluate_script('window.submittedFilters').scan("q[with_members][]=#{@bea.id}").one?,
           'The hidden selected member must be submitted exactly once; check the submit handler in app/assets/javascripts/reports.js'
    page.execute_script("document.getElementById('report-filter-form').submit()")

    assert_selector '.member-name', text: 'Ada Aardvark', wait: 10
    assert page.has_selector?('.member-name', text: 'Bea Badger'),
           'A selected member hidden by the other filters must get a card, as the notice says; ' \
           'chosen members replace the other filters in normalize (app/models/reports/selection.rb)'
    assert_no_selector '.member-name', text: 'Cy Cormorant'
  end

  test "Select all checks only the members shown, leaving hidden ones alone" do
    open_membership_cards_filters

    check 'Badger, Bea'
    check 'Alpha'
    assert_member_options 'Aardvark, Ada'

    click_on 'Select all'
    assert_checked_field 'Aardvark, Ada'
    assert_selector '#member-filter-hidden-notice', exact_text: '1 selected member is hidden by the other filters and will still be included.'
    assert_selector '#report-filter-modal.show'

    uncheck 'Alpha'
    assert_member_options 'Aardvark, Ada', 'Badger, Bea', 'Cormorant, Cy'
    assert_checked_field 'Aardvark, Ada'
    assert_checked_field 'Badger, Bea'
    assert_unchecked_field 'Cormorant, Cy'
    assert_no_selector '#member-filter-hidden-notice:not([hidden])'
  end

  test "Deselect all unchecks only the members shown, leaving hidden selections in place" do
    open_membership_cards_filters

    check 'Aardvark, Ada'
    check 'Badger, Bea'
    check 'Cormorant, Cy'
    check 'Alpha'
    assert_member_options 'Aardvark, Ada'

    click_on 'Deselect all'
    assert_unchecked_field 'Aardvark, Ada'
    assert_selector '#member-filter-hidden-notice', exact_text: '2 selected members are hidden by the other filters and will still be included.'
    assert_selector '#report-filter-modal.show'

    uncheck 'Alpha'
    assert_member_options 'Aardvark, Ada', 'Badger, Bea', 'Cormorant, Cy'
    assert_unchecked_field 'Aardvark, Ada'
    assert_checked_field 'Badger, Bea'
    assert_checked_field 'Cormorant, Cy'
  end

  test "Clear selections unchecks every member, shown and hidden, and removes the hidden-member notice" do
    open_membership_cards_filters

    check 'Aardvark, Ada'
    check 'Badger, Bea'
    check 'Alpha'
    assert_member_options 'Aardvark, Ada'
    assert_selector '#member-filter-hidden-notice', exact_text: '1 selected member is hidden by the other filters and will still be included.'

    click_on 'Clear selections'
    assert_unchecked_field 'Aardvark, Ada'
    assert_selector '#member-filter-hidden-notice[role="status"]', visible: :all
    assert_no_selector '#member-filter-hidden-notice:not([hidden])'
    assert_selector '#report-filter-modal.show'

    uncheck 'Alpha'
    assert_member_options 'Aardvark, Ada', 'Badger, Bea', 'Cormorant, Cy'
    assert_unchecked_field 'Aardvark, Ada'
    assert_unchecked_field 'Badger, Bea'
    assert_unchecked_field 'Cormorant, Cy'
    assert_no_selector '#member-filter-hidden-notice:not([hidden])'
  end

  test "each format button submits the filters to its own endpoint" do
    visit reports_path
    click_on 'Member List'

    within '#report-filter-modal' do
      assert_selector '#report-filter-form', wait: 10
      view = find_button('View')
      download = find_button('Download CSV')
      assert_equal reports_member_list_path, URI(view[:formaction]).path
      assert_equal reports_member_list_path(format: :csv), URI(download[:formaction]).path
      assert_equal 'report-filter-form', view[:form]
      assert_equal 'report-filter-form', download[:form]
    end
  end

  test "the View button of the Member List shows the HTML list of the members who pass the filters" do
    visit reports_path
    click_on 'Member List'

    within '#report-filter-modal' do
      assert_selector '#report-filter-form', wait: 10
      find('label[for="tag-mode-include"]').click
      check 'Alpha'
      click_on 'View'
    end

    assert_current_path reports_member_list_path, wait: 10
    assert_selector 'td', text: 'Aardvark'
    assert_no_selector 'td', text: 'Badger'
    assert_no_selector 'td', text: 'Cormorant'
  end

  private

  def create_active_person(first_name, last_name, tags: [])
    person = create_person(first_name: first_name, last_name: last_name, tags: tags)
    create_membership(members: [person], periods: [@periods[:latest]])
    person
  end

  def sign_in_as_manager
    warm_up_assets
    sign_in_through_form create_user(role: 'manager')
  end

  def warm_up_assets
    unless $system_assets_warmed
      ActionDispatch::Integration::Session.new(Rails.application).get('/users/sign_in')
      $system_assets_warmed = true
    end
    using_wait_time(120) do
      visit new_user_session_path
      assert_field 'Email'
    end
  end

  def open_membership_cards_filters
    visit reports_path
    click_on 'Membership Cards'
    assert_selector '#report-filter-form #member-filter-options input[type=checkbox]', minimum: 1, wait: 10
  end

  def close_filter_modal
    3.times do
      find('#report-filter-modal .btn-close').click
      return if has_no_selector?('#report-filter-modal.show', wait: 1)
    end
    assert_no_selector '#report-filter-modal.show'
  end

  def assert_member_options(*labels)
    assert_selector '#member-filter-options input[type=checkbox]', count: labels.size, wait: 10
    labels.each { |label| assert_selector '#member-filter-options label', text: label }
  end
end
