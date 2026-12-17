require 'test_helper'

class StateTest < ActiveSupport::TestCase
  test "the abbreviation is stripped and upcased" do
    assert_equal 'NY', State.create!(name: 'New York', abbreviation: ' ny ').abbreviation
  end

  test "the abbreviation must be exactly two letters" do
    ['N', 'NYC', 'N1', '1', ''].each do |value|
      state = State.new(name: 'Somewhere', abbreviation: value)
      assert_not state.valid?, "#{value.inspect} should not be accepted as a state abbreviation"
      assert state.errors[:abbreviation].any?
    end
    assert_includes State.new(name: 'Somewhere', abbreviation: 'NYC').tap(&:valid?).errors[:abbreviation], 'must be two letters'
  end

  test "a new state sharing an abbreviation is rejected until the sharing is confirmed" do
    State.create!(name: 'Armed Forces Europe', abbreviation: 'AE')
    state = State.new(name: 'Armed Forces Africa', abbreviation: 'ae')

    assert_not state.valid?
    assert state.shared_abbreviation_needs_confirmation?
    assert_equal ['AE is also used by Armed Forces Europe. To use it anyway, tick the confirmation box and save again'],
                 state.errors[:abbreviation]
  end

  test "ticking the confirmation lets a state share an abbreviation" do
    State.create!(name: 'Armed Forces Europe', abbreviation: 'AE')

    assert State.new(name: 'Armed Forces Africa', abbreviation: 'AE', confirm_shared_abbreviation: '1').valid?
    assert_not State.new(name: 'Armed Forces Africa', abbreviation: 'AE', confirm_shared_abbreviation: '0').valid?,
               'a "0" from an unticked box must not count as confirmation'
  end

  test "the sharing warning lists every state that uses the abbreviation" do
    State.create!(name: 'Armed Forces Europe', abbreviation: 'AE')
    State.create!(name: 'Armed Forces Africa', abbreviation: 'AE', confirm_shared_abbreviation: true)

    assert_equal ['Armed Forces Africa', 'Armed Forces Europe'], State.new(abbreviation: 'AE').states_sharing_abbreviation
  end

  test "renaming a state that already shares an abbreviation does not ask again" do
    State.create!(name: 'Armed Forces Europe', abbreviation: 'AE')
    second = State.create!(name: 'Armed Forces Africa', abbreviation: 'AE', confirm_shared_abbreviation: true)

    second.name = 'Armed Forces Middle East'
    assert second.valid?, 'only a changed abbreviation needs confirmation; check the if: condition on shared_abbreviation_confirmed'
  end

  test "changing an abbreviation to one another state uses needs confirmation" do
    State.create!(name: 'Armed Forces Europe', abbreviation: 'AE')
    other = create_state(name: 'Elsewhere', abbreviation: 'QA')

    other.abbreviation = 'ae'
    assert_not other.valid?
    assert other.shared_abbreviation_needs_confirmation?
  end

  test "a state in use by an address cannot be deleted, counting deleted addresses" do
    state = create_state(name: 'Testland', abbreviation: 'QT')
    create_address(create_membership, state: state).discard

    assert_not state.destroy
    assert_equal ["Testland can't be deleted, because 1 address still uses it"], state.errors.full_messages
  end
end
