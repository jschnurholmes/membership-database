require 'test_helper'

class Reports::MemberDirectoryTest < ActionDispatch::IntegrationTest

  CONTACT_HEADERS = ['Phone 1', 'Phone 1 Type', 'Phone 2', 'Phone 2 Type', 'Phone 3', 'Phone 3 Type',
                     'Email 1', 'Email 1 Type', 'Email 2', 'Email 2 Type',
                     'Address 1', 'Address 1 Type', 'Address 2', 'Address 2 Type'].freeze
  HEADER = ['Membership ID', 'Member ID', 'Membership Type', 'Mailing Preferences', 'Expiration Date',
            'Last Name', 'First Name', 'Preferred Name', *CONTACT_HEADERS].freeze

  setup do
    @periods = create_current_periods
    @family = create_membership_type(name: 'Family')
    old_type = create_membership_type(name: 'Old')
    banned = create_tag(name: 'banned')
    caller_tag = create_tag(name: 'caller')
    teacher = create_tag(name: 'teacher', priority: 1)

    @alice = create_person(first_name: 'Alice', last_name: 'Avery', preferred_name: 'Ally', tags: [teacher])
    create_phone_number(@alice, phone_number: '7185550100', type: create_phone_type(name: 'Mobile'))
    create_email_address(@alice, email: 'ally@example.org', type: create_email_type(name: 'Personal'))
    @bob = create_person(first_name: 'Bob', last_name: 'Avery', tags: [caller_tag])
    gus = create_person(first_name: 'Gus', last_name: 'Gone', tags: [teacher])
    @couple = create_membership(members: [@alice, @bob, gus], periods: [@periods[:previous], @periods[:latest]],
                                membership_type: @family, mailing_preference: create_mailing_preference(name: 'Email'))
    create_address(@couple, line_1: '1 Main St', line_2: 'Apt 2', city: 'Brooklyn', zip_code: '11201',
                            state: create_state(name: 'New York', abbreviation: 'NY'), address_type: create_address_type(name: 'Home'))
    gus.destroy

    @carol = create_person(first_name: 'Carol', last_name: 'Cole')
    @single = create_membership(members: [@carol], periods: [@periods[:expired]])

    @dave = create_person(first_name: 'Dave', last_name: 'Dunn', tags: [banned])
    @old = create_membership(members: [@dave], periods: [@periods[:latest]], membership_type: old_type)
    old_type.destroy

    sign_in create_user(role: 'manager')
  end

  test "lists one row per undeleted member with membership and name columns, and a Y column per tag in the report" do
    rows = member_directory(:get, tag_mode: 'include')

    assert_equal HEADER + %w[Banned Caller Teacher], @header,
                 'Tag columns should follow the contact columns, ordered by priority then name and titleized'
    assert_equal({
      @alice.id => [@couple.id, @alice.id, 'Family', 'Email', '2027-08-31', 'Avery', 'Alice'],
      @bob.id   => [@couple.id, @bob.id, 'Family', 'Email', '2027-08-31', 'Avery', 'Bob'],
      @carol.id => [@single.id, @carol.id, 'Individual', '', '2025-08-31', 'Cole', 'Carol'],
      @dave.id  => [@old.id, @dave.id, 'Old', '', '2027-08-31', 'Dunn', 'Dave']
    }.transform_values { |row| row.map(&:to_s) }, rows.transform_values { |row| row.first(7) },
                 'Expected one row per undeleted member; check member_directory_csv in app/helpers/reports_helper.rb')
    assert_equal({ @alice.id => ['', '', 'Y'], @bob.id => ['', 'Y', ''], @carol.id => ['', '', ''], @dave.id => ['Y', '', ''] },
                 rows.transform_values { |row| row.last(3) })
  end

  test "the Preferred Name column holds the name to print: the preferred name if set, otherwise the full name" do
    rows = member_directory(:get, tag_mode: 'include')
    preferred = HEADER.index('Preferred Name')

    assert_equal 'Ally', rows[@alice.id][preferred]
    assert_equal 'Bob Avery', rows[@bob.id][preferred],
                 'The column feeds mail merge and label templates directly, so it should fall back to the full display name; ' \
                 'check member_directory_csv in app/helpers/reports_helper.rb'
  end

  test "each phone, email, and address appears under its own column with its type under the Type column" do
    row = HEADER.zip(member_directory(:post, tag_mode: 'include', tag_names: %w[teacher])[@alice.id]).to_h

    assert_equal({
      'Phone 1 Type' => 'Mobile', 'Phone 1' => '(718) 555-0100', 'Phone 2 Type' => '', 'Phone 2' => '',
      'Phone 3 Type' => '', 'Phone 3' => '',
      'Email 1 Type' => 'Personal', 'Email 1' => 'ally@example.org', 'Email 2 Type' => '', 'Email 2' => '',
      'Address 1 Type' => 'Home', 'Address 1' => "1 Main St\nApt 2\nBrooklyn, New York 11201",
      'Address 2 Type' => '', 'Address 2' => ''
    }, row.slice(*CONTACT_HEADERS),
                 'Each phone, email, and address should sit under its own heading with its type in the following Type column; ' \
                 'check that the headers in member_directory_csv (app/helpers/reports_helper.rb) match the order the values are appended')
  end

  test "the tag filter names only passing members and drops tag columns no one in the report holds" do
    rows = member_directory(:post, tag_mode: 'include', tag_names: %w[teacher], in_membership_periods: [''])

    assert_equal [@alice.id], rows.keys, 'Bob shares the membership but lacks the tag, so he should not get a row'
    assert_equal HEADER + %w[Teacher], @header
  end

  test "the membership type filter, including deleted types, keeps only memberships of the chosen types" do
    assert_equal [@dave.id], member_directory(:get, tag_mode: 'exclude', with_membership_types: ['deleted']).keys
    assert_equal [@alice.id, @bob.id].sort,
                 member_directory(:post, tag_mode: 'exclude', with_membership_types: [@family.id.to_s]).keys.sort
  end

  test "the membership period filter keeps only memberships recorded in a chosen period" do
    assert_equal [@carol.id], member_directory(:post, tag_mode: 'exclude', in_membership_periods: [@periods[:expired].id.to_s]).keys
  end

  private

  def member_directory(method, query)
    send(method, reports_member_directory_path(format: :csv), params: { q: query })
    assert_response :success
    csv = parsed_csv_response
    @header = csv.headers
    csv.to_h { |row| [row['Member ID'].to_i, row.fields.map(&:to_s)] }
  end
end
