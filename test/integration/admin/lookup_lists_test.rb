require 'test_helper'

class Admin::LookupListsTest < ActionDispatch::IntegrationTest
  setup { sign_in create_user(role: 'admin') }

  def row_for(text)
    css_select('tbody tr').find { |row| row.text.include?(text) } || flunk("no table row mentions #{text.inspect}")
  end

  test "address types list shows how many addresses use each type and hides Delete for used ones" do
    used = create_address_type(name: 'Home')
    create_address_type(name: 'Seasonal')
    membership = create_membership
    create_address(membership, address_type: used)
    create_address(membership, address_type: used, line_1: '2 Main St')

    get admin_address_types_path
    assert_response :success

    home = row_for('Home')
    assert_includes home.text, '2 addresses'
    assert_select home, 'input[type=submit][value=?]', 'Delete', count: 0
    seasonal = row_for('Seasonal')
    assert_includes seasonal.text, '0 addresses'
    assert_select seasonal, 'form[action=?]', admin_address_type_path(AddressType.find_by!(name: 'Seasonal'))
  end

  test "soft-deleted addresses still count as uses in the list" do
    type = create_address_type(name: 'Home')
    create_address(create_membership, address_type: type).discard

    get admin_address_types_path

    assert_includes row_for('Home').text, '1 address'
    assert_select 'form[action=?]', admin_address_type_path(type), count: 0
  end

  test "mailing preferences list counts memberships" do
    preference = create_mailing_preference(name: 'Email only')
    create_membership(mailing_preference: preference)

    get admin_mailing_preferences_path
    assert_includes row_for('Email only').text, '1 membership'
  end

  test "creating a value strips the name and confirms with a notice" do
    assert_difference -> { PhoneType.count }, 1 do
      post admin_phone_types_path, params: { phone_type: { name: '  Cell  ' } }
    end

    assert_redirected_to admin_phone_types_path
    assert_equal 'Phone type Cell was created.', flash[:notice]
    assert PhoneType.exists?(name: 'Cell')
  end

  test "a duplicate name differing only by case is refused with the error shown" do
    create_phone_type(name: 'Cell')

    assert_no_difference -> { PhoneType.count } do
      post admin_phone_types_path, params: { phone_type: { name: 'cell' } }
    end

    assert_response :unprocessable_entity
    assert_select '.alert-danger li', text: 'Name has already been taken'
  end

  test "renaming a value updates it" do
    type = create_email_type(name: 'Personal')

    patch admin_email_type_path(type), params: { email_type: { name: 'Home' } }

    assert_redirected_to admin_email_types_path
    assert_equal 'Home', type.reload.name
    assert_equal 'Email type Home was updated.', flash[:notice]
  end

  test "deleting an unused value removes it" do
    type = create_email_type(name: 'Personal')

    delete admin_email_type_path(type)

    assert_redirected_to admin_email_types_path
    assert_equal 'Email type Personal was deleted.', flash[:notice]
    assert_not EmailType.exists?(type.id)
  end

  test "deleting a value that is in use is refused with the reason" do
    type = create_address_type(name: 'Home')
    create_address(create_membership, address_type: type)

    delete admin_address_type_path(type)

    assert_redirected_to admin_address_types_path
    assert_match(/\AHome can't be deleted, because 1 address still /, flash[:alert])
    assert AddressType.exists?(type.id)
  end

  test "states list shows name and abbreviation columns" do
    create_state(name: 'Testland', abbreviation: 'QT')

    get admin_states_path

    assert_select 'th', text: 'Name'
    assert_select 'th', text: 'Abbreviation'
    assert_includes row_for('Testland').text, 'QT'
  end

  test "a state is created with its abbreviation normalized" do
    post admin_states_path, params: { state: { name: 'Testland', abbreviation: ' qt ' } }

    assert_redirected_to admin_states_path
    assert_equal 'QT', State.find_by!(name: 'Testland').abbreviation
  end

  test "a state sharing an abbreviation is refused until the confirmation box is ticked" do
    create_state(name: 'Armed Forces Europe', abbreviation: 'AE')

    assert_no_difference -> { State.count } do
      post admin_states_path, params: { state: { name: 'Armed Forces Africa', abbreviation: 'AE' } }
    end

    assert_response :unprocessable_entity
    assert_select '.alert-danger li', text: /AE is also used by Armed Forces Europe/
    assert_select 'input[type=checkbox][name=?]', 'state[confirm_shared_abbreviation]'
    assert_select 'label', text: 'Yes, AE should be shared with Armed Forces Europe'

    assert_difference -> { State.count }, 1 do
      post admin_states_path, params: { state: { name: 'Armed Forces Africa', abbreviation: 'AE', confirm_shared_abbreviation: '1' } }
    end
    assert_redirected_to admin_states_path
  end

  test "the confirmation box is not offered when the abbreviation is unshared" do
    post admin_states_path, params: { state: { name: 'Testland', abbreviation: 'QT1' } }

    assert_response :unprocessable_entity
    assert_select 'input[name=?]', 'state[confirm_shared_abbreviation]', count: 0
  end

  test "an unticked confirmation box still refuses the shared abbreviation" do
    create_state(name: 'Armed Forces Europe', abbreviation: 'AE')

    post admin_states_path, params: { state: { name: 'Armed Forces Africa', abbreviation: 'AE', confirm_shared_abbreviation: '0' } }

    assert_response :unprocessable_entity
    assert_not State.exists?(name: 'Armed Forces Africa')
  end
end
