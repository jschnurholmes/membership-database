require 'test_helper'

class LookupValueTest < ActiveSupport::TestCase
  test "names are stripped of surrounding whitespace" do
    assert_equal 'Home', AddressType.create!(name: "  Home \n").name
  end

  test "a blank name is rejected" do
    assert_not AddressType.new(name: '   ').valid?
  end

  test "names are unique ignoring case within a list" do
    create_phone_type(name: 'Mobile')

    duplicate = PhoneType.new(name: 'mOBILE ')
    assert_not duplicate.valid?, 'a phone type differing only by case and padding should count as a duplicate; check LookupValue validates uniqueness'
    assert_includes duplicate.errors[:name], 'has already been taken'
  end

  test "the same name may exist in different lists" do
    create_phone_type(name: 'Work')
    assert EmailType.new(name: 'Work').valid?, 'uniqueness must be per list, not across lookup lists'
  end

  test "a type used by an address cannot be deleted and says how many addresses use it" do
    type = create_address_type(name: 'Home')
    membership = create_membership
    create_address(membership, address_type: type)
    create_address(membership, address_type: type, line_1: '2 Main St')

    assert_not type.destroy
    assert_equal ["Home can't be deleted, because 2 addresses still use it"], type.errors.full_messages
    assert AddressType.exists?(type.id)
  end

  test "a single use is described in the singular" do
    type = create_address_type(name: 'Home')
    create_address(create_membership, address_type: type)

    type.destroy
    assert_equal ["Home can't be deleted, because 1 address still uses it"], type.errors.full_messages,
                 'with one use the verb must be singular ("1 address still uses it"); check ensure_unused in app/models/concerns/lookup_value.rb'
  end

  test "soft-deleted addresses still count as uses" do
    type = create_address_type(name: 'Home')
    address = create_address(create_membership, address_type: type)
    address.discard

    assert_equal 1, type.uses_count, 'deleted addresses keep pointing at the type, so they must be counted; check uses_by_id uses unscoped'
    assert_not type.destroy
  end

  test "an unused value can be deleted" do
    type = create_email_type(name: 'Personal')
    assert type.destroy
    assert_not EmailType.exists?(type.id)
  end

  test "a mailing preference counts memberships, including soft-deleted ones" do
    preference = create_mailing_preference(name: 'Email only')
    create_membership(mailing_preference: preference).discard

    assert_equal 1, preference.uses_count
    assert_not preference.destroy
    assert_match(/\AEmail only can't be deleted, because 1 membership still /, preference.errors.full_messages.sole)
  end

  test "phone and email types count the numbers and addresses that use them" do
    person = create_person
    phone_type = create_phone_type(name: 'Cell')
    email_type = create_email_type(name: 'Work')
    create_phone_number(person, type: phone_type)
    create_email_address(person, type: email_type)

    assert_equal 1, phone_type.uses_count
    assert_equal 1, email_type.uses_count
    assert_not phone_type.destroy
    assert_not email_type.destroy
  end
end
