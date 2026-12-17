require 'test_helper'

class PersonTest < ActiveSupport::TestCase
  test "display name is the preferred name when given, otherwise the non-blank name parts" do
    assert_equal 'Ada Lovelace', create_person(first_name: 'Ada', middle_name: '', last_name: 'Lovelace').display_name
    assert_equal 'Ada King Lovelace', create_person(first_name: 'Ada', middle_name: 'King', last_name: 'Lovelace').display_name
    assert_equal 'Countess', create_person(first_name: 'Ada', last_name: 'Lovelace', preferred_name: 'Countess').display_name
    assert_equal 'Ada Lovelace', create_person(first_name: 'Ada', last_name: 'Lovelace', preferred_name: '').display_name,
                 'A blank preferred name should fall back to the full name; check Person#display_name'
  end

  test "active? agrees with Membership.active_on for each kind of membership" do
    periods = create_current_periods
    cases = {
      'current period' => [create_membership(periods: [periods[:latest]]), true],
      'expired period only' => [create_membership(periods: [periods[:expired]]), false],
      'no period' => [create_membership, false],
      'deleted membership' => [create_membership(periods: [periods[:latest]]).tap(&:destroy), false]
    }

    cases.each do |label, (membership, expected)|
      person = create_person
      Membership.unscoped.find(membership.id).members << person
      assert_equal expected, person.active?, "Person#active? is wrong for a person whose membership has a #{label}"
      assert_equal Membership.active_on(Organization.today).joins(:members).exists?(memberships_people: { person_id: person.id }),
                   person.active?, "Person#active? should match Membership.active_on (#{label})"
    end
  end

  test "a person whose membership expires today is still active late in the evening Eastern" do
    membership = create_membership(periods: [create_period('2025-06-16', '2026-06-15')])
    person = create_person
    membership.members << person

    assert person.active?,
           'At 21:00 Eastern it is already the 16th in UTC; Person#active? must default to Organization.today, not Date.today'
  end

  test "expiration date is the latest expiration across the person's memberships, or N/A without one" do
    periods = create_current_periods
    person = create_person
    create_membership(members: [person], periods: [periods[:expired]])
    create_membership(members: [person], periods: [periods[:previous], periods[:latest]])
    create_membership(members: [person], periods: [create_period('2027-05-01', '2028-08-31')]).destroy

    assert_equal Date.new(2027, 8, 31), person.reload.expiration_date,
                 'expiration_date should be the latest expiration among undeleted memberships; check Person#expiration_date'
    assert_equal 'N/A', create_person.expiration_date
  end

  test "tags_attributes= keeps the selected tags, drops ones marked for removal, and ignores blank selections" do
    keep = create_tag
    remove = create_tag
    add = create_tag
    person = create_person(tag_ids: [keep.id, remove.id])

    person.update!(tags_attributes: {
      '0' => { 'id' => keep.id.to_s, '_destroy' => '0' },
      '1' => { 'id' => remove.id.to_s, '_destroy' => '1' },
      '2' => { 'id' => add.id.to_s },
      '3' => { 'id' => '' }
    })

    assert_equal [keep.id, add.id].sort, person.reload.tag_ids.sort,
                 'Saving the tag fields should leave exactly the kept and added tags; check Person#tags_attributes='
  end

  test "tags_attributes= with every tag removed clears the person's tags" do
    tag = create_tag
    person = create_person(tag_ids: [tag.id])

    person.update!(tags_attributes: { '0' => { 'id' => tag.id.to_s, '_destroy' => '1' } })

    assert_empty person.reload.tags
  end

  test "blank phone and email rows from the form are skipped, filled ones are saved" do
    phone_type = create_phone_type
    email_type = create_email_type
    person = create_person(
      phone_numbers_attributes: {
        '0' => { 'phone_number' => '7185550100', 'type_id' => phone_type.id.to_s },
        '1' => { 'phone_number' => '', 'type_id' => phone_type.id.to_s }
      },
      email_addresses_attributes: {
        '0' => { 'email' => 'ada@example.org', 'type_id' => email_type.id.to_s },
        '1' => { 'email' => '', 'type_id' => email_type.id.to_s }
      }
    )

    assert_equal ['7185550100'], person.phone_numbers.pluck(:phone_number),
                 'An empty phone row should be ignored, not saved or rejected as invalid; check reject_if in app/models/person.rb'
    assert_equal ['ada@example.org'], person.email_addresses.pluck(:email),
                 'An empty email row should be ignored, not saved or rejected as invalid; check reject_if in app/models/person.rb'
  end

  test "phone and email rows marked for removal are deleted even when their value was cleared" do
    person = create_person
    phone = create_phone_number(person)
    email = create_email_address(person)

    person.update!(
      phone_numbers_attributes: { '0' => { 'id' => phone.id.to_s, 'phone_number' => '', '_destroy' => '1' } },
      email_addresses_attributes: { '0' => { 'id' => email.id.to_s, 'email' => '', '_destroy' => '1' } }
    )

    assert_empty person.phone_numbers.reload, 'A phone marked for removal should be deleted; check allow_destroy and reject_if'
    assert_empty person.email_addresses.reload, 'An email marked for removal should be deleted; check allow_destroy and reject_if'
  end

  test "people and memberships get a token on creation that does not change on update" do
    person = create_person
    membership = create_membership

    assert person.token.present?
    assert membership.token.present?
    assert_equal person.token, Person.find(person.id).token, 'The token should be saved with the person'

    original = person.token
    person.update!(first_name: 'Augusta')
    assert_equal original, person.reload.token,
                 'Editing a person must keep their token, or printed membership cards stop matching; check Tokenable'

    original = membership.token
    membership.update!(renewal_date: Time.current)
    assert_equal original, membership.reload.token
  end

  test "each person gets a different token" do
    tokens = Array.new(5) { create_person.token }

    assert_equal tokens.uniq, tokens
  end
end
