require 'test_helper'
require 'minitest/mock'

class HealthTest < ActionDispatch::IntegrationTest
  test "the database health check answers 200 to a signed-out request when the database responds" do
    get '/up/db'

    assert_response :ok, "GET /up/db should return 200 while the database answers, so the load balancer keeps the instance in service. Check HealthController#db"
  end

  test "the database health check answers 503 when the database query fails" do
    ActiveRecord::Base.connection.stub(:execute, ->(*) { raise ActiveRecord::ConnectionNotEstablished }) do
      get '/up/db'
    end

    assert_response :service_unavailable, "GET /up/db should return 503 when the database query raises, so the load balancer can take the instance out of service. Check HealthController#db"
  end
end
