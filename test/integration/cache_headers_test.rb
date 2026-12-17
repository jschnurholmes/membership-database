require 'test_helper'

class CacheHeadersTest < ActionDispatch::IntegrationTest
  test "a signed-in page tells browsers and proxies not to store it" do
    sign_in create_user(role: 'manager')

    get memberships_path

    assert_response :ok
    assert_includes response.headers['Cache-Control'], 'no-store',
                    "Member pages should send Cache-Control: no-store so member data is not kept in browser or proxy caches. Check ApplicationController#set_cache_buster"
    assert_equal 'no-cache', response.headers['Pragma'],
                 "Member pages should send Pragma: no-cache for older proxies. Check ApplicationController#set_cache_buster"
    assert_equal 'Fri, 01 Jan 1990 00:00:00 GMT', response.headers['Expires'],
                 "Member pages should send a past Expires date so caches treat them as stale. Check ApplicationController#set_cache_buster"
  end
end
