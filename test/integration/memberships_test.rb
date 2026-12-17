require 'test_helper'

class MembershipsTest < ActionDispatch::IntegrationTest
  setup do
    @periods = create_current_periods
    @type = default_membership_type
    @state = create_state(name: 'New York', abbreviation: 'NY')
    @address_type = create_address_type(name: 'Home')
    sign_in create_user(role: 'manager')
  end

  test "the memberships list shows type, latest period, members, and mailing preference and hides deleted memberships" do
    ann = create_person(first_name: 'Ann', last_name: 'Lee')
    bob = create_person(first_name: 'Bob', last_name: 'Lee')
    pref = create_mailing_preference(name: 'Email only')
    shown = create_membership(members: [ann, bob], periods: [@periods[:previous], @periods[:latest]], mailing_preference: pref)
    gone = create_membership(members: [create_person], periods: [@periods[:latest]])
    gone.destroy

    get memberships_path

    assert_response :success
    rows = membership_rows
    assert_equal [shown.id.to_s], rows.map { |row| row[0] }
    assert_equal [@type.name, @periods[:latest].to_s, 'Ann Lee & Bob Lee', 'Email only'], rows.first[1..4]
  end

  test "member names with HTML are escaped in the member links on the list and the membership page" do
    person = create_person(first_name: '<script>alert(1)</script>', last_name: 'Tom & Jerry')
    membership = create_membership(members: [person], periods: [@periods[:latest]])

    [memberships_path, membership_path(membership)].each do |path|
      get path

      assert_response :success
      assert_select 'script', text: /alert\(1\)/, count: 0
      assert_includes response.body, '&lt;script&gt;alert(1)&lt;/script&gt; Tom &amp; Jerry',
                      "#{path} should show the member's name escaped; check member_name_links in app/helpers/memberships_helper.rb"
      assert_select "a[href='#{person_path(person)}']", text: '<script>alert(1)</script> Tom & Jerry'
    end
  end

  test "the membership page shows type, period, members, addresses, and history" do
    ann = create_person(first_name: 'Ann', last_name: 'Lee')
    membership = create_membership(members: [ann], periods: [@periods[:previous], @periods[:latest]])
    create_address(membership, line_1: '1 Main St', line_2: 'Apt 2', city: 'Brooklyn', zip_code: '11201', state: @state, address_type: @address_type)

    get membership_path(membership)

    assert_response :success
    assert_select '.field', text: /#{@type.name}/
    assert_select '.field', text: /#{Regexp.escape(@periods[:latest].to_s)}/
    assert_select "a[href='#{person_path(ann)}']", text: 'Ann Lee'
    assert_select 'p', text: /1 Main St, Apt 2\s*Brooklyn, NY 11201/
    history = Nokogiri::HTML(response.body).css('h3 ~ p').map { |p| p.text.strip }
    assert_equal ["#{@periods[:latest].effective_date} - #{@periods[:latest].expiration_date}",
                  "#{@periods[:previous].effective_date} - #{@periods[:previous].expiration_date}"], history
  end

  test "creating a membership gives it the latest period and records the current members" do
    ann = create_person(first_name: 'Ann', last_name: 'Lee')
    bob = create_person(first_name: 'Bob', last_name: 'Lee')
    pref = create_mailing_preference(name: 'Mail')
    get new_membership_path
    [ann, bob].each { |person| assert_select "input[type=checkbox][name='membership[member_ids][]'][value='#{person.id}']" }
    params = nested_params(form_pairs(css_form))
    params['membership'].merge!('membership_type_id' => @type.id.to_s, 'mailing_preference_id' => pref.id.to_s,
                                'member_ids' => [ann.id.to_s, bob.id.to_s])
    params['membership']['addresses_attributes']['0'].merge!('line_1' => '1 Main St', 'city' => 'Brooklyn', 'zip_code' => '11201')

    assert_difference -> { Membership.count }, 1 do
      post memberships_path, params: params
    end

    membership = Membership.last
    assert_redirected_to membership_path(membership)
    assert_equal [@periods[:latest]], membership.membership_periods.to_a
    assert_equal [ann.id, bob.id].sort, membership.members.map(&:id).sort
    assert_equal [ann.id, bob.id].sort, membership.membership_records.first.members.sort,
                 'the membership record for the latest period should list the members as of creation'
    assert_equal pref, membership.mailing_preference
    assert_equal ['1 Main St'], membership.addresses.map(&:line_1)
  end

  test "a membership saved with the new form's address left blank stores no address" do
    ann = create_person(first_name: 'Ann', last_name: 'Lee')
    get new_membership_path
    params = nested_params(form_pairs(css_form))
    params['membership']['member_ids'] = [ann.id.to_s]

    post memberships_path, params: params

    membership = Membership.last
    assert_empty membership.addresses.to_a,
                 'saving the new membership form without filling in the pre-built address must not store an empty address ' \
                 '(accepts_nested_attributes_for :addresses reject_if in app/models/membership.rb)'
  end

  test "a membership saved with only part of the new form's address filled in keeps that address" do
    ann = create_person(first_name: 'Ann', last_name: 'Lee')
    get new_membership_path
    params = nested_params(form_pairs(css_form))
    params['membership']['member_ids'] = [ann.id.to_s]
    params['membership']['addresses_attributes']['0']['city'] = 'Brooklyn'

    post memberships_path, params: params

    assert_equal ['Brooklyn'], Membership.last.addresses.map(&:city)
  end

  test "an address row added on the edit form and left blank stores no address" do
    membership = create_membership(members: [create_person], periods: [@periods[:latest]])
    get edit_membership_path(membership)
    params = nested_params(form_pairs(css_form))
    link = Nokogiri::HTML(response.body).at_css("a.add_fields[aria-label='Add address']")
    template = Nokogiri::HTML.fragment(link['data-fields'])
    row_pairs = form_pairs(template).map { |name, value| [name.sub("[#{link['data-id']}]", '[9001]'), value] }
    (params['membership']['addresses_attributes'] ||= {}).merge!(nested_params(row_pairs)['membership']['addresses_attributes'])

    patch membership_path(membership), params: params

    assert_empty membership.reload.addresses.to_a,
                 'a blank row from the edit form\'s "Add address" button must not store an empty address'
  end

  test "the edit form shows the current values and an update changes type, mailing preference, and members" do
    ann = create_person(first_name: 'Ann', last_name: 'Lee')
    bob = create_person(first_name: 'Bob', last_name: 'Lee')
    new_type = create_membership_type(name: 'Family')
    pref = create_mailing_preference(name: 'Mail')
    membership = create_membership(members: [ann], periods: [@periods[:latest]])
    get edit_membership_path(membership)
    params = nested_params(form_pairs(css_form))
    assert_equal [ann.id.to_s], params['membership']['member_ids']
    params['membership'].merge!('membership_type_id' => new_type.id.to_s, 'mailing_preference_id' => pref.id.to_s,
                                'member_ids' => [bob.id.to_s])

    patch membership_path(membership), params: params

    assert_redirected_to membership_path(membership)
    membership.reload
    assert_equal new_type, membership.membership_type
    assert_equal pref, membership.mailing_preference
    assert_equal [bob], membership.members.to_a
  end

  test "submitting the edit form with every member unchecked empties the membership" do
    ann = create_person(first_name: 'Ann', last_name: 'Lee')
    membership = create_membership(members: [ann], periods: [@periods[:latest]])
    get edit_membership_path(membership)
    params = nested_params(form_pairs(css_form))
    params['membership'].delete('member_ids')

    patch membership_path(membership), params: params

    assert_redirected_to membership_path(membership)
    assert_empty membership.reload.members.to_a
    assert_equal [ann], Person.all.to_a, 'removing a member from a membership must not delete the person'
  end

  test "editing a membership can add an address and remove an existing one" do
    membership = create_membership(members: [create_person], periods: [@periods[:latest]])
    old = create_address(membership, line_1: '1 Old St', state: @state, address_type: @address_type)
    get edit_membership_path(membership)
    params = nested_params(form_pairs(css_form))
    params['membership']['addresses_attributes'].values.find { |a| a['id'] == old.id.to_s }['_destroy'] = '1'
    link = Nokogiri::HTML(response.body).at_css("a.add_fields[aria-label='Add address']")
    template = Nokogiri::HTML.fragment(link['data-fields'])
    row_pairs = form_pairs(template).map { |name, value| [name.sub("[#{link['data-id']}]", '[9001]'), value] }
    new_row = nested_params(row_pairs)['membership']['addresses_attributes']
    new_row.values.first.merge!('line_1' => '2 New St', 'city' => 'Queens', 'zip_code' => '11101')
    params['membership']['addresses_attributes'].merge!(new_row)

    patch membership_path(membership), params: params

    assert_equal ['2 New St'], membership.reload.addresses.map(&:line_1)
    assert Address.with_discarded.find(old.id).discarded?, 'a removed address should be discarded, not hard-deleted'
  end

  test "deleting a membership discards it and keeps its members" do
    ann = create_person
    membership = create_membership(members: [ann], periods: [@periods[:latest]])

    delete membership_path(membership)

    assert_redirected_to memberships_path
    assert Membership.with_discarded.find(membership.id).discarded?
    assert_includes Person.all.to_a, ann
    get memberships_path
    assert_empty membership_rows
  end

  test "renewing adds the latest period, records today, and shows a success notice" do
    ann = create_person(first_name: 'Ann', last_name: 'Lee')
    membership = create_membership(members: [ann], periods: [@periods[:previous]])

    post renew_membership_path(membership)

    assert_redirected_to membership_path(membership)
    follow_redirect!
    assert_select '.alert-success', text: "Membership for Ann Lee is valid for the period #{@periods[:latest]}"
    membership.reload
    assert_equal [@periods[:previous], @periods[:latest]].map(&:id).sort, membership.membership_periods.map(&:id).sort
    assert_equal Organization.today, membership.renewal_date.in_time_zone(Organization.time_zone).to_date
    latest_record = membership.membership_records.find_by!(membership_period: @periods[:latest])
    assert_equal [ann.id], latest_record.members, 'the renewal should record the current members for the new period'
  end

  test "renewing a second time shows the already-renewed alert and adds nothing" do
    membership = create_membership(members: [create_person], periods: [@periods[:previous]])
    post renew_membership_path(membership)

    assert_no_difference -> { membership.membership_records.count } do
      post renew_membership_path(membership)
    end

    assert_redirected_to membership_path(membership)
    follow_redirect!
    assert_select '.alert-danger', text: /Membership could not be renewed: .*already contains current period/
  end

  test "renewing with a chosen active type switches the type and renews" do
    new_type = create_membership_type(name: 'Family')
    membership = create_membership(members: [create_person], periods: [@periods[:previous]])

    post renew_membership_path(membership), params: { membership_type_id: new_type.id }

    assert_redirected_to membership_path(membership)
    membership.reload
    assert_equal new_type, membership.membership_type
    assert_includes membership.membership_periods.to_a, @periods[:latest]
  end

  test "renewing a membership whose type was deleted, without choosing a new type, changes nothing" do
    doomed = create_membership_type(name: 'Retired')
    membership = create_membership(members: [create_person], periods: [@periods[:previous]], membership_type: doomed)
    doomed.destroy

    post renew_membership_path(membership)

    assert_redirected_to membership_path(membership)
    follow_redirect!
    assert_select '.alert-danger', text: /Membership could not be renewed: .*Retired has been deleted/
    membership.reload
    assert_equal [@periods[:previous]], membership.membership_periods.to_a
    assert_nil membership.renewal_date
    assert_equal doomed.id, membership.membership_type_id
  end

  test "a failed renewal does not keep the newly chosen type" do
    new_type = create_membership_type(name: 'Family')
    membership = create_membership(members: [create_person], periods: [@periods[:latest]])

    post renew_membership_path(membership), params: { membership_type_id: new_type.id }

    assert_equal @type, membership.reload.membership_type,
                 'when renewal fails the chosen type should not be saved (rollback in MembershipsController#renew)'
  end

  test "the memberships list is not served as CSV" do
    create_membership(members: [create_person], periods: [@periods[:latest]])

    get memberships_path(format: :csv)

    assert_response :not_acceptable
  end

  test "the member choices on a latest-period membership are its own members, people with no membership, and people whose latest membership is older" do
    own = create_person(first_name: 'Own', last_name: 'Member')
    membership = create_membership(members: [own], periods: [@periods[:latest]])
    unattached = create_person(first_name: 'No', last_name: 'Membership')
    lapsed = create_person(first_name: 'Old', last_name: 'Member')
    create_membership(members: [lapsed], periods: [@periods[:expired]])
    renewed_elsewhere = create_person(first_name: 'Other', last_name: 'Current')
    create_membership(members: [renewed_elsewhere], periods: [@periods[:latest]])

    get edit_membership_path(membership)

    assert_equal [own, unattached, lapsed].map(&:id).sort, candidate_ids,
                 'people already in a different membership of the latest period must not be offered (current_and_potential_members)'
  end

  test "the member choices on a membership outside the latest period are its own members and people who are not currently active" do
    own = create_person(first_name: 'Own', last_name: 'Member')
    membership = create_membership(members: [own], periods: [@periods[:previous]])
    unattached = create_person(first_name: 'No', last_name: 'Membership')
    active_elsewhere = create_person(first_name: 'Active', last_name: 'Elsewhere')
    create_membership(members: [active_elsewhere], periods: [@periods[:latest]])

    get edit_membership_path(membership)

    assert_equal [own, unattached].map(&:id).sort, candidate_ids
  end

  test "an unchecked-by-default candidate is unchecked and a current member is checked" do
    own = create_person(first_name: 'Own', last_name: 'Member')
    free = create_person(first_name: 'Free', last_name: 'Person')
    membership = create_membership(members: [own], periods: [@periods[:latest]])

    get edit_membership_path(membership)

    assert_select "input#person_#{own.id}[checked]", 1
    assert_select "input#person_#{free.id}[checked]", 0
  end

  test "sorting by the Membership type column orders memberships by type name, including deleted types, blanks first" do
    types = %w[Beta Gamma Alpha Delta].map { |name| create_membership_type(name: name) }
    memberships = types.map { |type| create_membership(members: [create_person], periods: [@periods[:latest]], membership_type: type) }
    types.last.destroy
    untyped = create_membership(members: [create_person], periods: [@periods[:latest]], membership_type: nil)

    follow_sort_link(1)
    assert_equal [[untyped, ''], [memberships[2], 'Alpha'], [memberships[0], 'Beta'], [memberships[3], 'Delta'], [memberships[1], 'Gamma']].map { |m, t| [m.id.to_s, t] },
                 membership_rows.map { |row| [row[0], row[1]] },
                 'The Membership type column should sort by type name (deleted types too) via membership_type_name; ' \
                 'check app/views/memberships/index.html.haml'

    follow_current_sort_link(1)
    assert_equal %w[Gamma Delta Beta Alpha] + [''], membership_rows.map { |row| row[1] },
                 'A second click on the Membership type column should sort by type name descending'
  end

  test "sorting by the period column orders memberships by their latest period, with no period last in both directions" do
    renewed = create_membership(members: [create_person], periods: [@periods[:expired], @periods[:latest]])
    previous = create_membership(members: [create_person], periods: [@periods[:previous]])
    expired = create_membership(members: [create_person], periods: [@periods[:expired]])
    no_period = create_membership(members: [create_person])

    follow_sort_link(2)
    assert_equal [expired, previous, renewed, no_period].map { |m| m.id.to_s }, membership_rows.map { |row| row[0] },
                 'The period column should sort by each membership\'s latest period (membership_periods.latest); ' \
                 'check Membership.sort_by_latest_period_asc'

    follow_current_sort_link(2)
    assert_equal [renewed, previous, expired, no_period].map { |m| m.id.to_s }, membership_rows.map { |row| row[0] },
                 'A second click on the period column should sort by latest period descending; check Membership.sort_by_latest_period_desc'
  end

  test "sorting by the member names column orders memberships by the names shown, blanks first" do
    cora = create_membership(members: [create_person(first_name: 'Cora', last_name: 'Test')], periods: [@periods[:latest]])
    couple = create_membership(members: [create_person(first_name: 'Zed', last_name: 'Test'), create_person(first_name: 'Abe', last_name: 'Test')],
                               periods: [@periods[:latest]])
    bea = create_membership(members: [create_person(first_name: 'Ann', middle_name: ' ', last_name: 'Test', preferred_name: 'Bea')],
                            periods: [@periods[:latest]])
    gone = create_person(first_name: 'Aaron', last_name: 'Gone')
    only_deleted = create_membership(members: [gone], periods: [@periods[:latest]])
    gone.destroy

    follow_sort_link(3)
    assert_equal [[only_deleted, ''], [bea, 'Bea'], [cora, 'Cora Test'], [couple, 'Zed Test & Abe Test']].map { |m, n| [m.id.to_s, n] },
                 membership_rows.map { |row| [row[0], row[3]] },
                 'The member names column should sort by the display names it shows, joined in person id order; ' \
                 'check Membership.sort_by_member_names_asc and the member names cell in app/views/memberships/index.html.haml'

    follow_current_sort_link(3)
    assert_equal ['Zed Test & Abe Test', 'Cora Test', 'Bea', ''], membership_rows.map { |row| row[3] },
                 'A second click on the member names column should sort descending; check Membership.sort_by_member_names_desc'
  end

  test "sorting by the mailing preference column orders memberships by preference name, blanks first" do
    memberships = %w[Beta Gamma Alpha].map do |name|
      create_membership(members: [create_person], periods: [@periods[:latest]], mailing_preference: create_mailing_preference(name: name))
    end
    none = create_membership(members: [create_person], periods: [@periods[:latest]])

    follow_sort_link(4)
    assert_equal [[none, ''], [memberships[2], 'Alpha'], [memberships[0], 'Beta'], [memberships[1], 'Gamma']].map { |m, n| [m.id.to_s, n] },
                 membership_rows.map { |row| [row[0], row[4]] },
                 'The mailing preference column should sort by preference name via mailing_preference_name; ' \
                 'check app/views/memberships/index.html.haml and MailingPreference.ransackable_attributes'

    follow_current_sort_link(4)
    assert_equal ['Gamma', 'Beta', 'Alpha', ''], membership_rows.map { |row| row[4] },
                 'A second click on the mailing preference column should sort by preference name descending'
  end

  test "ties in a sorted column still list every membership exactly once across pages" do
    type = create_membership_type(name: 'Same')
    memberships = Array.new(3) { create_membership(members: [create_person], periods: [@periods[:latest]], membership_type: type) }

    pages = (1..3).map do |page|
      get memberships_path, params: { q: { s: 'membership_type_name asc' }, limit: 1, page: page }
      membership_rows.map { |row| row[0] }
    end

    assert_equal memberships.map { |m| m.id.to_s }.sort, pages.flatten.sort,
                 'Memberships with the same type should each appear on exactly one page, none repeated or skipped'
  end

  test "the Renew links on the memberships list and the membership page post to that membership's renew action" do
    membership = create_membership(members: [create_person], periods: [@periods[:previous]])

    [memberships_path, membership_path(membership)].each do |path|
      get path
      renew = css_select('a[data-method=post]').select { |link| link.text.strip == 'Renew' }
      assert_equal [renew_membership_path(membership)], renew.map { |link| link['href'] },
                   "#{path} should have one Renew link posting to #{renew_membership_path(membership)}; check the Renew link in its view"
    end
  end

  test "a viewer sees memberships without Renew, Edit, Delete, or New buttons" do
    membership = create_membership(members: [create_person], periods: [@periods[:previous]])
    sign_in create_user(role: 'viewer')

    [memberships_path, membership_path(membership)].each do |path|
      get path
      assert_response :success
      %w[Renew Edit Delete New].each do |label|
        assert_select 'a, button', { text: label, count: 0 },
                      "A viewer can't use #{label}, so #{path} shouldn't offer it; check the policy check around that button in the view"
      end
    end
  end

  private

  def membership_rows
    Nokogiri::HTML(response.body).css('table tbody tr').map { |tr| tr.css('td').map { |td| td.text.strip } }
  end

  def follow_sort_link(column)
    get memberships_path
    href = Nokogiri::HTML(response.body).css('table thead th')[column].at_css('a')['href']
    get href
    assert_response :success
  end

  def follow_current_sort_link(column)
    get Nokogiri::HTML(response.body).css('table thead th')[column].at_css('a')['href']
    assert_response :success
  end

  def candidate_ids
    Nokogiri::HTML(response.body).css("input[name='membership[member_ids][]']").map { |el| el['value'].to_i }.sort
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
end
