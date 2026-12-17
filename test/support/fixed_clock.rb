module FixedClock
  TODAY = Date.new(2026, 6, 15)

  def self.included(base)
    base.setup { travel_to Organization.time_zone.local(TODAY.year, TODAY.month, TODAY.day, 21) }
    base.teardown { travel_back }
  end
end
