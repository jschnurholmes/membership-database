unless ENV['RAILS_ENV'].nil? || ENV['RAILS_ENV'] == 'test'
  abort "Refusing to run tests with RAILS_ENV=#{ENV['RAILS_ENV']}: tests empty the database they run against. " \
        'Run them with RAILS_ENV=test (for example `docker compose exec -e RAILS_ENV=test app bin/rails test`).'
end
ENV['RAILS_ENV'] = 'test'
ENV['TZ'] = 'UTC'

require_relative '../config/environment'
abort "Refusing to run tests: Rails.env is #{Rails.env}, not test." unless Rails.env.test?

require 'rails/test_help'

Dir[File.join(__dir__, 'support', '**', '*.rb')].sort.each { |file| require file }

class ActiveSupport::TestCase
  parallelize(workers: :number_of_processors, threshold: 100)

  include Factories
  include FixedClock
end

class ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ::ResponseAssertions
end
