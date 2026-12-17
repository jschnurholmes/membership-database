require 'test_helper'

class Reports::EmailListTest < ActionDispatch::IntegrationTest

  setup do
    @periods = create_current_periods
    banned = create_tag(name: 'banned')
    create_tag(name: 'deceased')

    ally = create_person(first_name: 'Alice', last_name: 'Avery', preferred_name: 'Ally')
    create_email_address(ally, email: 'ally@example.org')
    bob = create_person(first_name: 'Bob', last_name: 'Brown', tags: [banned])
    create_email_address(bob, email: 'bob@example.org')
    create_membership(members: [ally, bob], periods: [@periods[:latest]])

    carol = create_person(first_name: 'Carol', last_name: 'Cole')
    create_email_address(carol, email: 'carol@example.org')
    create_membership(members: [carol], periods: [@periods[:expired]])

    create_membership(members: [create_person(first_name: 'Dan', last_name: 'Doe')], periods: [@periods[:latest]])
    create_email_address(create_person(first_name: 'Erin', last_name: 'Ezra'), email: 'erin@example.org')

    gus = create_person(first_name: 'Gus', last_name: 'Gone')
    create_email_address(gus, email: 'gus@example.org')
    create_membership(members: [gus], periods: [@periods[:latest]])
    gus.destroy

    sign_in create_user(role: 'manager')
  end

  test "lists each undeleted member with an email as a display name and address, leaving out people without a membership or an email" do
    get reports_email_list_path, params: { q: { tag_mode: 'exclude' } }

    assert_response :success
    assert_equal 'text/plain', response.media_type
    assert_equal ['Ally <ally@example.org>', 'Bob Brown <bob@example.org>', 'Carol Cole <carol@example.org>'],
                 response.body.split(', ').sort,
                 'Expected "Name <email>" joined by ", " for members with an email only; check email_list_string in ' \
                 'app/helpers/reports_helper.rb'
  end

  test "the popup's default exclusions leave out tagged people" do
    post reports_email_list_path, params: { q: { tag_mode: 'exclude', tag_names: %w[banned deceased], in_membership_periods: [''] } }

    assert_response :success
    assert_equal ['Ally <ally@example.org>', 'Carol Cole <carol@example.org>'], response.body.split(', ').sort
  end

  test "the membership period filter keeps only people in a chosen period" do
    post reports_email_list_path, params: { q: { tag_mode: 'include', in_membership_periods: [@periods[:expired].id.to_s] } }

    assert_response :success
    assert_equal 'Carol Cole <carol@example.org>', response.body
  end

  test "a name containing a comma still yields one address per person" do
    Person.find_by!(first_name: 'Carol').update!(last_name: 'Cole, Jr.')

    post reports_email_list_path, params: { q: { tag_mode: 'include', in_membership_periods: [@periods[:expired].id.to_s] } }

    assert_response :success
    addresses = Mail::AddressList.new(response.body).addresses.map { |address| [address.display_name, address.address] }
    assert_equal [['Carol Cole, Jr.', 'carol@example.org']], addresses,
                 "A mail client reading the Email List #{response.body.inspect} should see one recipient; display names " \
                 'that need quoting must be quoted in email_list_string (app/helpers/reports_helper.rb)'
  end

  test "a name containing a double quote is escaped so it parses back to the same name" do
    Person.find_by!(first_name: 'Carol').update!(last_name: 'The "Cole"')

    post reports_email_list_path, params: { q: { tag_mode: 'include', in_membership_periods: [@periods[:expired].id.to_s] } }

    assert_response :success
    addresses = Mail::AddressList.new(response.body).addresses.map { |address| [address.display_name, address.address] }
    assert_equal [['Carol The "Cole"', 'carol@example.org']], addresses,
                 'A double quote in a name should be escaped so the Email List still parses to one recipient with the same ' \
                 'name; check email_list_string in app/helpers/reports_helper.rb'
  end

  test "an accented name is not encoded and parses back to the same name and address" do
    Person.find_by!(first_name: 'Carol').update!(first_name: 'José', last_name: 'Núñez')

    post reports_email_list_path, params: { q: { tag_mode: 'include', in_membership_periods: [@periods[:expired].id.to_s] } }

    assert_response :success
    assert_not_includes response.body, '=?',
                        'Accented names should stay readable, not become RFC 2047 encoded-words; check email_list_string in ' \
                        'app/helpers/reports_helper.rb'
    addresses = Mail::AddressList.new(response.body).addresses.map { |address| [address.display_name, address.address] }
    assert_equal [['José Núñez', 'carol@example.org']], addresses,
                 'The accented name should round-trip through the Email List; check email_list_string in ' \
                 'app/helpers/reports_helper.rb'
  end

  test "a name with no special characters is left unquoted" do
    post reports_email_list_path, params: { q: { tag_mode: 'include', in_membership_periods: [@periods[:expired].id.to_s] } }

    assert_response :success
    assert_equal 'Carol Cole <carol@example.org>', response.body,
                 'A name with no special characters should not be quoted; check email_list_string in ' \
                 'app/helpers/reports_helper.rb'
  end
end
