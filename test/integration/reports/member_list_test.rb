require 'test_helper'

class Reports::MemberListTest < ActionDispatch::IntegrationTest

  setup do
    @periods = create_current_periods
    @banned = create_tag(name: 'banned')
    create_tag(name: 'deceased')
    family = create_membership_type(name: 'Family')

    @alice = create_person(first_name: 'Alice', middle_name: 'Ada', last_name: 'Avery')
    @bob = create_person(first_name: 'Bob', last_name: 'Brown', preferred_name: 'Bobby', tags: [@banned])
    gus = create_person(first_name: 'Gus', last_name: 'Gone')
    @couple = create_membership(members: [@alice, @bob, gus], periods: [@periods[:previous], @periods[:latest]],
                                membership_type: family)
    create_membership(members: [@alice], periods: [@periods[:expired]])
    gus.destroy

    @carol = create_person(first_name: 'Carol', last_name: 'Cole')
    @single = create_membership(members: [@carol], periods: [@periods[:expired]])

    @erin = create_person(first_name: 'Erin', last_name: 'Ezra')

    sign_in create_user(role: 'manager')
  end

  test "the CSV lists every undeleted person with their latest membership, display name, and expiration date" do
    rows = member_list_csv(:get, tag_mode: 'exclude', active_on: '')

    assert_equal({
      @alice.id => [@couple.id.to_s, @alice.id.to_s, 'Alice Ada Avery', 'Family', '2027-08-31'],
      @bob.id   => [@couple.id.to_s, @bob.id.to_s, 'Bobby', 'Family', '2027-08-31'],
      @carol.id => [@single.id.to_s, @carol.id.to_s, 'Carol Cole', 'Individual', '2025-08-31'],
      @erin.id  => ['', @erin.id.to_s, 'Erin Ezra', '', 'N/A']
    }, rows,
                 'Expected each person with the membership whose latest period expires last; check member_list_csv in ' \
                 'app/helpers/reports_helper.rb')
  end

  test "the active on filter keeps only people whose membership covers that date" do
    assert_equal [@alice.id, @bob.id].sort, member_list_csv(:post, tag_mode: 'exclude', active_on: '2026-06-15').keys.sort
    assert_equal [@alice.id, @carol.id].sort, member_list_csv(:get, tag_mode: 'exclude', active_on: '2025-04-15').keys.sort
  end

  test "the popup's default exclusions leave out tagged people" do
    rows = member_list_csv(:post, tag_mode: 'exclude', tag_names: %w[banned deceased], active_on: '')
    assert_equal [@alice.id, @carol.id, @erin.id].sort, rows.keys.sort
    assert_equal [@bob.id], member_list_csv(:get, tag_mode: 'include', tag_names: %w[banned]).keys
  end

  test "the HTML list shows names and expiration dates" do
    post reports_member_list_path, params: { q: { tag_mode: 'exclude', active_on: '' } }

    assert_response :success
    assert_equal [%w[Avery Alice Ada 2027-08-31], ['Brown', 'Bob', '', '2027-08-31'], ['Cole', 'Carol', '', '2025-08-31'],
                  ['Ezra', 'Erin', '', 'N/A']],
                 table_rows.sort
  end

  test "sort links on a posted list drop the authenticity token and keep the filters" do
    post reports_member_list_path,
         params: { authenticity_token: 'posted-token', q: { tag_mode: 'exclude', tag_names: %w[banned], active_on: '', s: 'last_name asc' } }
    assert_response :success

    href = css_select('th a').find { |link| link.text.start_with?(Person.human_attribute_name(:last_name)) }&.[]('href')
    assert href, 'The Last Name column should have a sort link'
    refute_includes href, 'authenticity_token',
                    'A sort link must not carry the CSRF token into a GET URL; check report_sort_link in app/helpers/reports_helper.rb'

    get href
    assert_response :success
    assert_equal %w[Ezra Cole Avery], table_rows.map(&:first),
                 'Following the Last Name sort link should keep the tag filter and sort by last name descending'
  end

  test "the Expires sort link orders people by expiration date" do
    get reports_member_list_path, params: { q: { tag_mode: 'include', active_on: '2025-04-15' } }
    href = css_select('th a').find { |link| link.text.include?('Expires') }['href']

    get href
    ascending = table_rows.map(&:last)
    get css_select('th a').find { |link| link.text.include?('Expires') }['href']
    descending = table_rows.map(&:last)

    assert_equal [%w[2025-08-31 2027-08-31], %w[2027-08-31 2025-08-31]], [ascending, descending],
                 'Clicking Expires should sort by Person#expiration_date ascending, then descending; check the Expires ' \
                 'sort link in app/views/reports/member_list.html.haml and Person.sort_by_expiration_date_asc/desc'
  end

  test "the Expires sort puts people without a membership last in both directions, with ties in any order" do
    zane = create_person(first_name: 'Zane', last_name: 'Zimmer')
    create_membership(members: [zane], periods: [@periods[:expired]])
    [%w[Young Yolanda], %w[Xu Xavier]].each do |last, first|
      create_membership(members: [create_person(first_name: first, last_name: last)], periods: [@periods[:previous]])
    end
    create_person(first_name: 'Wanda', last_name: 'Wells')

    expected_groups = {
      '2025-08-31' => %w[Cole Zimmer], '2026-08-31' => %w[Xu Young], '2027-08-31' => %w[Avery Brown], 'N/A' => %w[Ezra Wells]
    }
    ascending_dates = expected_groups.flat_map { |date, names| [date] * names.size }
    dated, undated = ascending_dates.partition { |date| date != 'N/A' }
    message = 'N/A should come last when sorting by Expires either way; check Person.sort_by_expiration_date_asc/desc'

    { 'asc' => ascending_dates, 'desc' => dated.reverse + undated }.each do |direction, dates|
      get reports_member_list_path, params: { q: { tag_mode: 'exclude', active_on: '', s: "expiration_date #{direction}" } }
      rows = table_rows.map { |row| [row.first, row.last] }

      assert_equal dates, rows.map(&:last), "Expires #{direction}: #{message}"
      assert_equal expected_groups.transform_values(&:sort),
                   rows.group_by(&:last).transform_values { |group| group.map(&:first).sort },
                   "Expires #{direction} should list the same people under each date; #{message}"
    end
  end

  test "a person whose newer membership was created after an older one is listed under the newer membership" do
    dana = create_person(first_name: 'Dana', last_name: 'Dunn')
    create_membership(members: [dana], periods: [@periods[:expired]])
    newer = create_membership(members: [dana], periods: [@periods[:latest]], membership_type: create_membership_type(name: 'Student'))

    rows = member_list_csv(:get, tag_mode: 'exclude', active_on: '')

    assert_equal [newer.id.to_s, dana.id.to_s, 'Dana Dunn', 'Student', '2027-08-31'], rows[dana.id],
                 'The Member List should show the membership whose latest period expires last, not the first one created; ' \
                 'check member_list_csv in app/helpers/reports_helper.rb and Person#memberships.latest'
  end

  private

  def member_list_csv(method, query)
    send(method, reports_member_list_path(format: :csv), params: { q: query })
    assert_response :success
    csv = parsed_csv_response
    assert_equal ['Membership ID', 'Member ID', 'Name', 'Membership Type', 'Expiration Date'], csv.headers
    csv.to_h { |row| [row['Member ID'].to_i, row.fields.map(&:to_s)] }
  end

  def table_rows
    css_select('tbody tr').map { |row| row.css('td').map { |cell| cell.text.strip } }
  end
end
