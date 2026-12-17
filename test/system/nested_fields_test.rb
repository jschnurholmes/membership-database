require 'application_system_test_case'

class NestedFieldsTest < ApplicationSystemTestCase
  setup do
    @phone_type = create_phone_type(name: 'Mobile')
    @email_type = create_email_type(name: 'Personal')
    @address_type = create_address_type(name: 'Home')
    @state = create_state(name: 'New York', abbreviation: 'NY')
    warm_up_assets
    sign_in_through_form create_user(role: 'manager')
  end

  test "the person form saves exactly the phone and email rows still showing" do
    person = create_person(first_name: 'Ada', last_name: 'Lovelace')
    create_phone_number(person, phone_number: '7185550100', type: @phone_type)
    create_phone_number(person, phone_number: '7185550101', type: @phone_type)
    create_email_address(person, email: 'ada.old@example.org', type: @email_type)

    visit edit_person_path(person)

    phones = find('fieldset', text: 'Phone numbers')
    emails = find('fieldset', text: 'Email Addresses')

    remove_row phones.find("input[value='7185550100']")
    remove_row emails.find("input[value='ada.old@example.org']")

    phones.find('a[aria-label="Add phone number"]').click
    phones.all('input[type=tel]').last.set '7185550199'
    emails.find('a[aria-label="Add email address"]').click
    emails.all('input[type=email]').last.set 'ada.new@example.org'

    emails.find('a[aria-label="Add email address"]').click
    remove_row emails.all('input[type=email]').last

    click_on 'Save'
    assert_text 'Person was successfully updated.'

    person.reload
    assert_equal %w[7185550101 7185550199], person.phone_numbers.map(&:phone_number).sort,
                 'Removed phone rows must be deleted and added rows saved; check the _remove_field and add_fields handlers in app/assets/javascripts/people.js'
    assert_equal ['ada.new@example.org'], person.email_addresses.map(&:email),
                 'A removed email must be deleted, and an added row that was removed again must not be saved'
  end

  test "a removed row is hidden and its destroy flag is set to 1" do
    person = create_person(first_name: 'Ada', last_name: 'Lovelace')
    create_phone_number(person, phone_number: '7185550100', type: @phone_type)

    visit edit_person_path(person)
    field = find("input[value='7185550100']")
    row = field.ancestor('.form-group')
    destroy_flag = row.find('input[type=hidden][name$="[_destroy]"]', visible: :all)
    assert_not_equal '1', destroy_flag.value, 'A row that has not been removed must not be marked for deletion'

    row.find('a[aria-label="Remove phone number"]').click

    assert_no_selector "input[value='7185550100']"
    assert_equal '1', destroy_flag.value
  end

  test "the person form adds and removes tag rows" do
    alpha = create_tag(name: 'alpha')
    beta = create_tag(name: 'beta')
    gamma = create_tag(name: 'gamma')
    person = create_person(first_name: 'Ada', last_name: 'Lovelace', tags: [alpha, beta])

    visit edit_person_path(person)
    tags = find('fieldset', text: 'Tags')

    assert_equal 0, tags.all('select').size
    remove_row tags.find('a[aria-label="Remove tag alpha"]')
    tags.find('a[aria-label="Add tag"]').click
    tags.all('select').last.select 'gamma'

    click_on 'Save'
    assert_text 'Person was successfully updated.'

    assert_equal 2, person.reload.tags.count, 'Removing one tag row and adding another should leave two tags'
    assert_includes person.tags, gamma
  end

  test "the person form creates a person with its pre-built phone row and a row added before saving" do
    visit new_person_path
    fill_in 'First name', with: 'Grace'
    fill_in 'Last name', with: 'Hopper'

    phones = find('fieldset', text: 'Phone numbers')
    phones.find('input[type=tel]').set '7185550123'
    phones.find('a[aria-label="Add phone number"]').click
    assert_equal 2, phones.all('input[type=tel]').size, 'Add phone number should add a second phone row; check the add_fields handler in people.js'
    phones.all('input[type=tel]').last.set '7185550124'

    click_on 'Save'
    assert_text 'Person was successfully created.'

    assert_equal %w[7185550123 7185550124], Person.find_by!(last_name: 'Hopper').phone_numbers.map(&:phone_number).sort,
                 'Both the pre-built phone row and the added one should be saved'
  end

  test "the membership form saves exactly the address rows still showing" do
    person = create_person(first_name: 'Ada', last_name: 'Lovelace')
    membership = create_membership(members: [person], periods: [create_period('2026-05-01', '2027-08-31')])
    create_address(membership, line_1: '1 Old Street', city: 'Brooklyn', zip_code: '11201', state: @state, address_type: @address_type)

    visit edit_membership_path(membership)
    addresses = find('fieldset', text: 'Addresses')

    remove_row addresses.find("input[value='1 Old Street']")

    addresses.find('a[aria-label="Add address"]').click
    new_row = addresses.all('.form-group').last
    new_row.find('input[placeholder="Address Line 1"]').set '99 New Avenue'
    new_row.find('input[placeholder="City"]').set 'Queens'
    new_row.find('input[placeholder="Zip Code"]').set '11375'

    find('input[type=submit]').click
    assert_text '99 New Avenue'

    addresses_after = membership.reload.addresses
    assert_equal ['99 New Avenue'], addresses_after.map(&:line_1),
                 'The removed address must be deleted and the added one saved; check app/assets/javascripts/people.js'
    assert_equal ['Queens'], addresses_after.map(&:city)
  end

  private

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

  def remove_row(field)
    field.ancestor('.form-group').find('a._remove_field').click
  end
end
