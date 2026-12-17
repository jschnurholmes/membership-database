require 'test_helper'

class SeedsTest < ActiveSupport::TestCase
  SEEDED_MODELS = {
    'states' => State,
    'mailing_preferences' => MailingPreference,
    'phone_types' => PhoneType,
    'email_types' => EmailType,
    'address_types' => AddressType,
    'membership_types' => MembershipType,
    'tags' => Tag
  }.freeze

  setup do
    silence_warnings { load Rails.root.join('db/seeds.rb') }
  end

  test "db/seeds.rb creates every lookup value listed in db/seeds.yml" do
    expected = YAML.load_file(Rails.root.join('db/seeds.yml'))
    missing = SEEDED_MODELS.filter_map do |key, model|
      names = expected.fetch(key).map { |row| row['name'] } - model.pluck(:name)
      "#{key}: #{names.join(', ')}" if names.any?
    end

    assert_empty missing,
                 "db/seeds.rb left out lookup values that db/seeds.yml lists (#{missing.join('; ')}). " \
                 'A seed record failed validation; the seed loop uses create!, so check db/seeds.yml for entries State or another model rejects (for example a shared state abbreviation without confirm_shared_abbreviation)'
  end

  test "db/seeds.rb creates two membership periods" do
    assert_equal 2, MembershipPeriod.count,
                 "Seeding should create the current and next membership periods so the membership form has periods to pick. Check db/seeds.rb"
  end

  test "db/seeds.rb creates an admin user for the developer running the seeds" do
    assert User.admin.exists?(email: "#{ENV['USER'] || 'developer'}@example.com"),
           "Seeding should create an admin user using the developer's username so there is someone to sign in as. Check the Default User section of db/seeds.rb"
  end
end
