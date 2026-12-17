require 'test_helper'

class PaginationTest < ActionDispatch::IntegrationTest
  setup do
    sign_in create_user(role: 'viewer')
    now = Time.current
    Person.insert_all(Array.new(260) { |i| { first_name: 'P', last_name: format('Person%03d', i), created_at: now, updated_at: now } })
  end

  test "the people list shows 100 per page by default and the rest on the next page" do
    get people_path

    assert_equal 100, row_count
    assert_select 'ul.pagination', { minimum: 1 }, 'a pager should be shown when there is more than one page'

    get people_path(page: 3)

    assert_equal 60, row_count
  end

  test "limit=all shows every person and no pager" do
    get people_path(limit: 'all')

    assert_equal 260, row_count
    assert_select 'ul.pagination', 0
    assert_select "a.active[aria-current='true']", text: 'All'
  end

  test "a limit above 250 is capped at 250" do
    get people_path(limit: 1000)

    assert_equal 250, row_count, 'the page size should be capped at ApplicationController::PER_PAGE_OPTIONS.max'
  end

  test "a smaller limit is honored and marked as the current size" do
    get people_path(limit: 20)

    assert_equal 20, row_count
    assert_select "a.active[aria-current='true']", text: '20'
  end

  test "the per-page links keep the other query parameters and start over at the first page" do
    get people_path, params: { q: { active_on: '2026-06-15', s: 'last_name desc' }, limit: 20, page: 2 }

    hrefs = Nokogiri::HTML(response.body).css(".btn-group[aria-label='Records per page'] a").to_h { |a| [a.text.strip, a['href']] }
    assert_equal %w[20 50 100 250 All], hrefs.keys
    query = Rack::Utils.parse_nested_query(URI(hrefs['50']).query)
    assert_equal '50', query['limit']
    assert_equal({ 'active_on' => '2026-06-15', 's' => 'last_name desc' }, query['q'], 'the per-page links should keep the search and sort')
    assert_not_includes query, 'page', 'changing the page size should return to page 1 (per_page_link in app/helpers/pagination_helper.rb)'
    assert_equal 'all', Rack::Utils.parse_nested_query(URI(hrefs['All']).query)['limit']
  end

  test "the memberships list is paginated the same way" do
    Membership.insert_all(Array.new(120) { { membership_type_id: nil } })

    get memberships_path
    assert_equal 100, row_count

    get memberships_path(limit: 'all')
    assert_equal 120, row_count
    assert_select 'ul.pagination', 0
  end

  private

  def row_count
    assert_response :success
    Nokogiri::HTML(response.body).css('table tbody tr').size
  end
end
