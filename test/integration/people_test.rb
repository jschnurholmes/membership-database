require 'test_helper'

class PeopleTest < ActionDispatch::IntegrationTest
  setup do
    @periods = create_current_periods
    @phone_type = create_phone_type(name: 'Cell')
    @email_type = create_email_type(name: 'Home')
    sign_in create_user(role: 'manager')
  end

  test "the people list shows each person with their status and expiration date and hides deleted people" do
    active = create_person(first_name: 'Ann', last_name: 'Active')
    create_membership(members: [active], periods: [@periods[:latest]])
    inactive = create_person(first_name: 'Ian', last_name: 'Inactive')
    gone = create_person(first_name: 'Gil', last_name: 'Gone')
    gone.destroy

    get people_path

    assert_response :success
    rows = people_rows
    assert_equal [active.id.to_s, inactive.id.to_s], rows.map { |row| row[0] }, 'deleted people must not be listed'
    assert_equal 'Active', rows.first[6]
    assert_equal @periods[:latest].expiration_date.to_s, rows.first[7]
    assert_equal 'Inactive', rows.last[6]
    assert_equal 'N/A', rows.last[7]
  end

  test "searching with the Status: active box lists only people with a current membership" do
    active = create_person(last_name: 'Active')
    create_membership(members: [active], periods: [@periods[:previous]])
    lapsed = create_person(last_name: 'Lapsed')
    create_membership(members: [lapsed], periods: [@periods[:expired]])
    create_person(last_name: 'Never')

    get people_path, params: { q: { active_on: Organization.today.to_s } }

    assert_equal [active.id.to_s], people_rows.map { |row| row[0] },
                 'Status: active should list only people whose membership covers today; see Person.active_on'
  end

  test "the person page shows names, phones, emails, tags, and a link to the latest membership" do
    person = create_person(first_name: 'Ann', middle_name: 'Marie', last_name: 'Lee', preferred_name: 'Annie')
    create_phone_number(person, phone_number: '7185550123', type: @phone_type)
    create_email_address(person, email: 'ann@example.org', type: @email_type)
    person.tags << create_tag(name: 'volunteer')
    membership = create_membership(members: [person], periods: [@periods[:latest]])

    get person_path(person)

    assert_response :success
    assert_select 'h1', text: /Ann "Annie" Marie Lee/
    assert_select '.phone_number', text: /Cell: \(718\) 555-0123/
    assert_select '.email_address', text: /Home: ann@example.org/
    assert_select '.tag', text: /volunteer/
    assert_select "a[href='#{membership_path(membership)}']", text: 'View Membership'
  end

  test "a person whose name contains percent-brace text can be viewed and the name is shown as typed" do
    person = create_person(first_name: 'Ann', last_name: 'Pct%{x}')

    get person_path(person)

    assert_response :success
    assert_select 'h1', text: 'Ann Pct%{x}'
  end

  test "the new person form starts with one phone row and one email row" do
    get new_person_path

    assert_response :success
    assert_select "input[name='person[phone_numbers_attributes][0][phone_number]']", 1
    assert_select "input[name='person[email_addresses_attributes][0][email]']", 1
  end

  test "creating a person saves the phone, email, and tag fields exactly as the form submits them" do
    tag = create_tag(name: 'volunteer')
    get new_person_path
    params = nested_params(form_pairs(css_form))
    params['person'].merge!('first_name' => 'Ann', 'last_name' => 'Lee')
    params['person']['phone_numbers_attributes']['0'].merge!('phone_number' => '7185550123', 'type_id' => @phone_type.id.to_s)
    params['person']['email_addresses_attributes']['0'].merge!('email' => 'ann@example.org', 'type_id' => @email_type.id.to_s)
    params['person']['tags_attributes'] = added_row_params('Add tag', 'tags')
    params['person']['tags_attributes'].values.first['id'] = tag.id.to_s

    assert_difference -> { Person.count }, 1 do
      post people_path, params: params
    end

    person = Person.find_by!(last_name: 'Lee')
    assert_redirected_to person_path(person)
    assert_equal ['7185550123'], person.phone_numbers.map(&:phone_number)
    assert_equal @phone_type, person.phone_numbers.first.type
    assert_equal ['ann@example.org'], person.email_addresses.map(&:email)
    assert_equal [tag], person.tags.to_a
  end

  test "blank phone and email rows are ignored when creating a person" do
    get new_person_path
    params = nested_params(form_pairs(css_form))
    params['person'].merge!('first_name' => 'Ann', 'last_name' => 'Lee')

    post people_path, params: params

    person = Person.find_by!(last_name: 'Lee')
    assert_empty person.phone_numbers, 'a blank phone row should not create a phone number (reject_if in Person)'
    assert_empty person.email_addresses, 'a blank email row should not create an email address (reject_if in Person)'
  end

  test "editing a person changes names, phone, and email, and removes rows marked for removal" do
    person = create_person(first_name: 'Ann', last_name: 'Lee')
    phone = create_phone_number(person, phone_number: '7185550123', type: @phone_type)
    email = create_email_address(person, email: 'ann@example.org', type: @email_type)
    second_phone = create_phone_number(person, phone_number: '7185550199', type: @phone_type)
    get edit_person_path(person)
    params = nested_params(form_pairs(css_form))
    row = ->(attrs, record) { attrs.values.find { |a| a['id'] == record.id.to_s } }
    params['person']['last_name'] = 'Leigh'
    row.call(params['person']['phone_numbers_attributes'], phone)['phone_number'] = '7185550000'
    row.call(params['person']['phone_numbers_attributes'], second_phone)['_destroy'] = '1'
    row.call(params['person']['email_addresses_attributes'], email)['email'] = 'new@example.org'

    patch person_path(person), params: params

    assert_redirected_to person_path(person)
    person.reload
    assert_equal 'Leigh', person.last_name
    assert_equal ['7185550000'], person.phone_numbers.map(&:phone_number)
    assert_equal ['new@example.org'], person.email_addresses.map(&:email)
  end

  test "adding a tag and removing a tag in the edit form changes the person's tags" do
    kept = create_tag(name: 'kept')
    removed = create_tag(name: 'removed')
    added = create_tag(name: 'added')
    person = create_person
    person.tags << [kept, removed]
    get edit_person_path(person)
    params = nested_params(form_pairs(css_form))
    tags = params['person']['tags_attributes']
    tags.values.find { |a| a['id'] == removed.id.to_s }['_destroy'] = '1'
    new_row = added_row_params('Add tag', 'tags')
    new_row.values.first['id'] = added.id.to_s
    tags.merge!(new_row)

    patch person_path(person), params: params

    assert_equal [added.id, kept.id].sort, person.reload.tag_ids.sort
  end

  test "existing tags in the edit form show as text with a remove button and no dropdown" do
    plain = create_tag(name: 'plain')
    colored = create_tag(name: 'colored', color: 'ff0000')
    light = create_tag(name: 'light', color: 'ffff99')
    person = create_person
    person.tags << [plain, colored, light]

    get edit_person_path(person)

    fieldset = Nokogiri::HTML(response.body).css('fieldset').find { |f| f.at_css('legend')&.text.to_s.include?('Tags') }
    assert_equal 0, fieldset.css('select').size, 'persisted tag rows should not render a select; see app/views/people/_tags.html.haml'
    rows = fieldset.css('.form-group')
    assert_equal %w[colored light plain], rows.map { |r| r.at_css('span.rounded').text }.sort
    assert_equal ['Remove tag colored', 'Remove tag light', 'Remove tag plain'], rows.map { |r| r.at_css('a._remove_field')['aria-label'] }.sort
    colored_span = rows.map { |r| r.at_css('span.rounded') }.find { |s| s.text == 'colored' }
    plain_span = rows.map { |r| r.at_css('span.rounded') }.find { |s| s.text == 'plain' }
    assert_includes colored_span['class'].split, 'person-tag-colored'
    assert_empty plain_span['class'].split.grep(/\Aperson-tag-/), 'a tag without a color should not get a color class'
    assert_includes response.body, '.person-tag-colored'
    assert_includes colored_span['class'].split, 'text-dark'
    light_span = rows.map { |r| r.at_css('span.rounded') }.find { |s| s.text == 'light' }
    assert_includes light_span['class'].split, 'text-dark'
    assert_empty plain_span['class'].split.grep(/\Atext-/)
  end

  test "new tag rows added to the edit form still offer a dropdown of tags" do
    create_tag(name: 'offered')
    get edit_person_path(create_person)

    link = Nokogiri::HTML(response.body).at_css("a.add_fields[aria-label='Add tag']")
    template = Nokogiri::HTML.fragment(link['data-fields'])
    assert_equal ['offered'], template.css('select option').map(&:text)
  end

  test "deleting a person hides them from the people list and from their membership" do
    person = create_person(first_name: 'Ann', last_name: 'Gone')
    other = create_person(first_name: 'Bob', last_name: 'Stays')
    membership = create_membership(members: [person, other], periods: [@periods[:latest]])

    assert_no_difference -> { Person.with_discarded.count } do
      delete person_path(person)
    end

    assert_redirected_to people_path
    assert Person.with_discarded.find(person.id).discarded?, 'deleting a person should discard, not remove, the record'
    get people_path
    assert_equal [other.id.to_s], people_rows.map { |row| row[0] }
    assert_equal [other], membership.reload.members.to_a
    get membership_path(membership)
    assert_select 'a', text: 'Ann Gone', count: 0
    assert_select 'a', text: 'Bob Stays'
  end

  test "the QR code is an SVG that differs for each person and is stable for one person" do
    ann = create_person(first_name: 'Ann')
    bob = create_person(first_name: 'Bob')

    get qr_code_person_path(ann)
    assert_response :success
    assert_equal 'image/svg+xml', response.media_type
    assert_includes response.body, '<svg'
    ann_svg = response.body

    get qr_code_person_path(ann)
    assert_equal ann_svg, response.body, 'the same person should always get the same QR code'

    get qr_code_person_path(bob)
    assert_not_equal ann_svg, response.body, "each person's QR code should encode their own card data (token)"
  end

  test "sorting by the Status column lists active people first, then inactive people first" do
    people = Array.new(4) { |i| create_person(last_name: "S#{i}") }
    [people[0], people[2]].each { |person| create_membership(members: [person], periods: [@periods[:latest]]) }
    create_membership(members: [people[3]], periods: [@periods[:expired]])

    follow_header_link(6)
    assert_groups_in_order [['Active', [people[0], people[2]]], ['Inactive', [people[1], people[3]]]], 6,
                           'Status ascending should list active people (Membership.active_on today) first; check Person.sort_by_status_asc'

    follow_current_header_link(6)
    assert_groups_in_order [['Inactive', [people[1], people[3]]], ['Active', [people[0], people[2]]]], 6,
                           'Status descending should list inactive people first; check Person.sort_by_status_desc'
  end

  test "sorting by the Expiration Date column orders people by expiration date, with N/A last in both directions" do
    no_membership = create_person(last_name: 'None')
    two = create_person(last_name: 'Two')
    create_membership(members: [two], periods: [@periods[:expired]])
    create_membership(members: [two], periods: [@periods[:latest]])
    previous = create_person(last_name: 'Previous')
    create_membership(members: [previous], periods: [@periods[:previous]])
    expired = create_person(last_name: 'Expired')
    create_membership(members: [expired], periods: [@periods[:expired]])
    deleted_only = create_person(last_name: 'Deleted')
    create_membership(members: [deleted_only], periods: [@periods[:latest]]).destroy

    follow_header_link(7)
    assert_groups_in_order [['2025-08-31', [expired]], ['2026-08-31', [previous]], ['2027-08-31', [two]], ['N/A', [no_membership, deleted_only]]], 7,
                           'Expiration Date ascending should follow Person#expiration_date with N/A last; check Person.sort_by_expiration_date_asc'

    follow_current_header_link(7)
    assert_groups_in_order [['2027-08-31', [two]], ['2026-08-31', [previous]], ['2025-08-31', [expired]], ['N/A', [no_membership, deleted_only]]], 7,
                           'Expiration Date descending should follow Person#expiration_date with N/A last; check Person.sort_by_expiration_date_desc'
  end

  test "sorting by expiration date happens before pagination" do
    later = create_person(last_name: 'Later')
    create_membership(members: [later], periods: [@periods[:latest]])
    earlier = create_person(last_name: 'Earlier')
    create_membership(members: [earlier], periods: [@periods[:expired]])
    create_person(last_name: 'None')

    get people_path, params: { q: { s: 'expiration_date asc' }, limit: 1, page: 2 }

    assert_equal [later.id.to_s], people_rows.map { |row| row[0] },
                 'The second page of an expiration date sort should hold the second person in that order, not in id order'
  end

  test "names with HTML are shown escaped on the people list" do
    create_person(first_name: '<b>Bold</b>', last_name: 'Tom & Jerry', preferred_name: '<i>Tom</i>')

    get people_path

    assert_includes response.body, '&lt;b&gt;Bold&lt;/b&gt;', 'The first name must be HTML-escaped; check app/views/people/index.html.haml'
    assert_includes response.body, 'Tom &amp; Jerry'
    assert_select 'tbody b, tbody i', { count: 0 }, 'A name was rendered as HTML on the people list; check app/views/people/index.html.haml'
  end

  private

  def follow_header_link(column)
    get people_path
    get Nokogiri::HTML(response.body).css('table thead th')[column].at_css('a')['href']
    assert_response :success
  end

  def follow_current_header_link(column)
    get Nokogiri::HTML(response.body).css('table thead th')[column].at_css('a')['href']
    assert_response :success
  end

  def assert_groups_in_order(expected, column, message)
    actual = people_rows.slice_when { |a, b| a[column] != b[column] }.map { |group| [group.first[column], group.map { |row| row[0] }.sort] }
    assert_equal expected.map { |value, people| [value, people.map { |person| person.id.to_s }.sort] }, actual, message
  end

  def people_rows
    Nokogiri::HTML(response.body).css('table tbody tr').map { |tr| tr.css('td').map { |td| td.text.strip } }
  end

  def css_form
    Nokogiri::HTML(response.body).at_css('form.form-inline')
  end

  def form_pairs(form)
    form.css('input, select, textarea').filter_map do |el|
      name = el['name']
      next if name.blank? || el['disabled']
      case el.name
      when 'select'
        option = el.at_css('option[selected]') || el.at_css('option')
        [name, option['value']] if option
      when 'textarea'
        [name, el.text]
      else
        type = el['type'].to_s
        next if %w[submit button image reset file].include?(type)
        next if %w[checkbox radio].include?(type) && !el['checked']
        [name, el['value'].to_s]
      end
    end
  end

  def nested_params(pairs)
    Rack::Utils.parse_nested_query(URI.encode_www_form(pairs))
  end

  # The "add" button carries a template whose index the page's JavaScript replaces with a timestamp.
  def added_row_params(label, association)
    link = Nokogiri::HTML(response.body).at_css("a.add_fields[aria-label='#{label}']")
    template = Nokogiri::HTML.fragment(link['data-fields'])
    pairs = form_pairs(template).map { |name, value| [name.sub("[#{link['data-id']}]", '[9001]'), value] }
    nested_params(pairs)['person'][association + '_attributes']
  end
end
