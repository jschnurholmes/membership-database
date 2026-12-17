require 'application_system_test_case'

class MembershipTypesFilterTest < ApplicationSystemTestCase
  setup do
    create_membership_type(name: 'Live Type')
    create_membership_type(name: 'Gone Type').destroy
    unless $system_assets_warmed
      ActionDispatch::Integration::Session.new(Rails.application).get('/users/sign_in')
      $system_assets_warmed = true
    end
    using_wait_time(120) do
      visit new_user_session_path
      assert_field 'Email'
    end
    sign_in_through_form create_user(role: 'admin')
  end

  test "ticking Hide deleted reloads the list without deleted types, and unticking brings them back" do
    visit admin_membership_types_path
    assert_text 'Gone Type'

    check 'Hide deleted'
    assert_no_text 'Gone Type', wait: 10
    assert_text 'Live Type'

    uncheck 'Hide deleted'
    assert_text 'Gone Type', wait: 10
  end
end
