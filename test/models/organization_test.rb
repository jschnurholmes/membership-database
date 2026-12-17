require 'test_helper'

class OrganizationTest < ActiveSupport::TestCase
  test "today is the Eastern date in the evening, when UTC has already moved to the next day" do
    assert_equal Date.new(2026, 6, 16), Time.now.utc.to_date, 'The fixed clock should put UTC on the next day'

    assert_equal FixedClock::TODAY, Organization.today,
                 'Organization.today should follow the organization time zone, not UTC; check app/models/organization.rb'
  end
end
