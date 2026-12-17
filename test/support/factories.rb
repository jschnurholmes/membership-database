module Factories
  DEFAULT_PASSWORD = 'correct-horse-battery'.freeze

  def next_unique(prefix)
    @unique_counter = (@unique_counter || 0) + 1
    "#{prefix}#{@unique_counter}"
  end

  def create_user(role: 'manager', email: nil, password: DEFAULT_PASSWORD, **attributes)
    User.create!(email: email || "#{next_unique(role)}@example.com", password: password, role: role, **attributes)
  end

  def create_period(effective_date, expiration_date)
    MembershipPeriod.create!(effective_date: Date.parse(effective_date.to_s), expiration_date: Date.parse(expiration_date.to_s))
  end

  # Real periods overlap from May through August, so TODAY falls in both previous and latest.
  def create_current_periods
    {
      expired:  create_period('2024-05-01', '2025-08-31'),
      previous: create_period('2025-05-01', '2026-08-31'),
      latest:   create_period('2026-05-01', '2027-08-31')
    }
  end

  def create_membership_type(name: next_unique('Type'), cost: 30)
    MembershipType.create!(name: name, cost: cost)
  end

  def create_mailing_preference(name: next_unique('pref'))
    MailingPreference.create!(name: name)
  end

  def create_person(first_name: 'Ada', last_name: next_unique('Lovelace'), **attributes)
    Person.create!(first_name: first_name, last_name: last_name, **attributes)
  end

  def create_tag(name: next_unique('tag'), **attributes)
    Tag.create!(name: name, **attributes)
  end

  UNUSED_STATE_ABBREVIATIONS = ('QA'..'QZ').to_a.freeze

  def create_state(name: next_unique('State'), abbreviation: nil, **attributes)
    abbreviation ||= (UNUSED_STATE_ABBREVIATIONS - State.pluck(:abbreviation)).first
    State.create!(name: name, abbreviation: abbreviation, **attributes)
  end

  def create_address_type(name: next_unique('Home'))
    AddressType.create!(name: name)
  end

  def create_phone_type(name: next_unique('Mobile'))
    PhoneType.create!(name: name)
  end

  def create_email_type(name: next_unique('Personal'))
    EmailType.create!(name: name)
  end

  def default_membership_type
    @default_membership_type ||= MembershipType.find_by(name: 'Individual') || create_membership_type(name: 'Individual')
  end

  def create_membership(members: [], periods: [], membership_type: default_membership_type, mailing_preference: nil, **attributes)
    Membership.create!(members: members, membership_periods: periods, membership_type: membership_type,
                       mailing_preference: mailing_preference, **attributes)
  end

  def create_address(membership, line_1: '1 Main St', city: 'Brooklyn', zip_code: '11201', state: nil, address_type: nil, **attributes)
    membership.addresses.create!(line_1: line_1, city: city, zip_code: zip_code,
                                 state: state || State.find_by(abbreviation: 'NY') || create_state(name: 'New York', abbreviation: 'NY'),
                                 address_type: address_type || AddressType.first || create_address_type, **attributes)
  end

  def create_email_address(person, email: "#{next_unique('person')}@example.org", type: nil)
    person.email_addresses.create!(email: email, type: type || EmailType.first || create_email_type)
  end

  def create_phone_number(person, phone_number: '7185550100', type: nil)
    person.phone_numbers.create!(phone_number: phone_number, type: type || PhoneType.first || create_phone_type)
  end
end
