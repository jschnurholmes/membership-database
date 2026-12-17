require 'test_helper'

class Reports::AddressListTest < ActionDispatch::IntegrationTest

  HEADER = ['Mail Label', 'Address', 'City', 'St', 'Zip', 'Mailing Preference', 'Expiration Date'].freeze

  setup do
    @periods = create_current_periods
    @email_pref = create_mailing_preference(name: 'Email')
    @postal_pref = create_mailing_preference(name: 'Postal')
    create_tag(name: 'banned')
    deceased = create_tag(name: 'deceased')
    new_york = create_state(name: 'New York', abbreviation: 'NY')
    vermont = create_state(name: 'Vermont', abbreviation: 'VT')

    alice = create_person(first_name: 'Alice', last_name: 'Avery')
    bob = create_person(first_name: 'Bob', last_name: 'Avery', tags: [deceased])
    gus = create_person(first_name: 'Gus', last_name: 'Gone')
    @couple = create_membership(members: [alice, bob, gus], periods: [@periods[:previous], @periods[:latest]],
                                mailing_preference: @email_pref)
    create_address(@couple, line_1: '1 Main St', line_2: 'Apt 2', city: 'Brooklyn', zip_code: '11201', state: new_york)
    create_address(@couple, line_1: '9 Summer Ln', line_2: '', city: 'Hudson', zip_code: '12534', state: new_york)

    carol = create_person(first_name: 'Carol', last_name: 'Cole')
    single = create_membership(members: [carol], periods: [@periods[:expired], @periods[:previous]],
                               mailing_preference: @postal_pref)
    create_address(single, line_1: '5 Oak Ave', city: 'Burlington', zip_code: '05401', state: vermont)

    create_membership(members: [create_person(first_name: 'Dan', last_name: 'Doe')], periods: [@periods[:latest]],
                      mailing_preference: @email_pref)

    hal = create_person(first_name: 'Hal', last_name: 'Hidden')
    hals = create_membership(members: [hal], periods: [@periods[:latest]], mailing_preference: @email_pref)
    create_address(hals, line_1: '7 Gone Rd', city: 'Troy', zip_code: '12180', state: new_york)

    gus.destroy
    hal.destroy
    sign_in create_user(role: 'manager')
  end

  COUPLE_ROWS = [
    ['1 Main St, Apt 2', 'Brooklyn', 'NY', '11201', 'Email', '2027-08-31'],
    ['9 Summer Ln', 'Hudson', 'NY', '12534', 'Email', '2027-08-31']
  ].freeze
  CAROL_ROW = ['Carol Cole', '5 Oak Ave', 'Burlington', 'VT', '05401', 'Postal', '2026-08-31'].freeze

  test "the popup's default exclusions give one row per address, naming only members who pass the tag filter" do
    rows = address_list(:post, tag_mode: 'exclude', tag_names: %w[banned deceased], in_membership_periods: [''])

    assert_equal(COUPLE_ROWS.map { |row| ['Alice Avery', *row] } + [CAROL_ROW], rows,
                 'Expected one row per address of each membership with a passing member, labeled with only the passing ' \
                 'members, and memberships with no address or no undeleted member left out; check address_list_csv in ' \
                 'app/helpers/reports_helper.rb')
  end

  test "with no tags chosen every undeleted member is on the mail label" do
    rows = address_list(:get, tag_mode: 'exclude')

    assert_equal(COUPLE_ROWS.map { |row| ['Alice Avery & Bob Avery', *row] } + [CAROL_ROW], rows,
                 'The mail label should join every undeleted member with " & "')
  end

  test "include mode keeps only memberships with a tagged member and names only that member" do
    rows = address_list(:post, tag_mode: 'include', tag_names: %w[deceased])

    assert_equal(COUPLE_ROWS.map { |row| ['Bob Avery', *row] }, rows)
  end

  test "the mailing preference filter keeps only memberships with a chosen preference" do
    assert_equal [CAROL_ROW], address_list(:get, tag_mode: 'exclude', with_mailing_preferences: [@postal_pref.id.to_s])
  end

  test "the membership period filter keeps only memberships recorded in a chosen period" do
    assert_equal [CAROL_ROW], address_list(:post, tag_mode: 'exclude', in_membership_periods: [@periods[:expired].id.to_s])
    assert_equal(COUPLE_ROWS.map { |row| ['Alice Avery & Bob Avery', *row] },
                 address_list(:get, tag_mode: 'exclude', in_membership_periods: [@periods[:latest].id.to_s]))
  end

  private

  def address_list(method, query)
    send(method, reports_address_list_path(format: :csv), params: { q: query })
    assert_response :success
    csv = parsed_csv_response
    assert_equal HEADER, csv.headers
    csv.map { |row| [row[0].split(' & ').sort.join(' & '), *row.fields.drop(1)] }.sort
  end
end
