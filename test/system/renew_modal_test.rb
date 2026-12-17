require 'application_system_test_case'

class RenewModalTest < ApplicationSystemTestCase
  setup do
    @periods = create_current_periods
    @old_type = create_membership_type(name: 'Retired Type')
    @new_type = create_membership_type(name: 'Current Type')
    @member = create_person(first_name: 'Ada', last_name: 'Lovelace')
    @membership = create_membership(members: [@member], periods: [@periods[:previous]], membership_type: @old_type)
    @old_type.destroy
    warm_up_assets
    sign_in_through_form create_user(role: 'manager')
  end

  test "renewing a membership whose type was deleted asks for a current type and renews with it" do
    visit membership_path(@membership)
    click_on 'Renew'

    within '.modal.show' do
      assert_text "This membership's type, Retired Type, has been deleted. Choose a current type to renew."
      assert_no_select 'Membership type', with_options: ['Retired Type']
      select 'Current Type', from: 'Membership type'
      click_on 'Update and renew'
    end

    assert_text 'is valid for the period', wait: 10
    @membership.reload
    assert_equal @new_type, @membership.membership_type
    assert_equal @periods[:latest], @membership.membership_periods.latest
  end

  test "the renew popup will not submit until a type is chosen" do
    visit membership_path(@membership)
    click_on 'Renew'

    within('.modal.show') { click_on 'Update and renew' }

    assert_current_path membership_path(@membership)
    assert_selector '.modal.show'
    assert_equal [@periods[:previous]], @membership.reload.membership_periods.to_a,
                 'Renewing without choosing a type must not renew; check the required select in app/views/memberships/_renew_modal.html.haml'
  end

  test "the Renew button on the Memberships list opens the popup for that membership" do
    other = create_membership(members: [create_person(first_name: 'Bea', last_name: 'Badger')],
                              periods: [@periods[:previous]], membership_type: @new_type)

    visit memberships_path
    within(find('tr', text: 'Lovelace')) { click_on 'Renew' }

    within '.modal.show' do
      assert_text 'Retired Type, has been deleted'
      select 'Current Type', from: 'Membership type'
      click_on 'Update and renew'
    end

    assert_text 'is valid for the period', wait: 10
    assert_equal @new_type, @membership.reload.membership_type
    assert_equal [@periods[:previous]], other.reload.membership_periods.to_a, 'Only the membership whose popup was used should be renewed'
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
end
