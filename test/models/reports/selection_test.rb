require 'test_helper'

class Reports::SelectionTest < ActiveSupport::TestCase
  setup do
    periods = create_current_periods
    @banned = create_tag(name: 'banned')
    @teacher = create_tag(name: 'teacher')
    @alice = create_person(first_name: 'Alice', tags: [@banned])
    @bob = create_person(first_name: 'Bob', tags: [@teacher])
    @carol = create_person(first_name: 'Carol')
    @couple = create_membership(members: [@alice, @bob], periods: [periods[:latest]])
    @single = create_membership(members: [@carol], periods: [periods[:expired]])
    @periods = periods
  end

  test "include mode keeps only people who have one of the tags" do
    result = Reports::Selection.new(Person, tag_mode: 'include', tag_names: %w[banned teacher]).result
    assert_equal [@alice, @bob].map(&:id).sort, result.pluck(:id).sort
  end

  test "exclude mode keeps everyone without the tags, including people with no tags at all" do
    result = Reports::Selection.new(Person, tag_mode: 'exclude', tag_names: %w[banned]).result
    assert_equal [@bob, @carol].map(&:id).sort, result.pluck(:id).sort,
                 'Excluding a tag should keep untagged people; check normalize in app/models/reports/selection.rb'
  end

  test "a tag mode with no tags chosen filters nothing" do
    result = Reports::Selection.new(Person, tag_mode: 'exclude', tag_names: ['']).result
    assert_equal [@alice, @bob, @carol].map(&:id).sort, result.pluck(:id).sort,
                 'The popup always sends a tag mode; with no tags checked the report should include everyone'
  end

  test "members_of returns every member when no person filter is set, even with membership filters" do
    selection = Reports::Selection.new(Membership, with_membership_types: [default_membership_type.id.to_s])
    assert_equal [@alice, @bob].map(&:id).sort, selection.members_of(@couple).map(&:id).sort
  end

  test "members_of drops members who fail the tag filter" do
    selection = Reports::Selection.new(Membership, tag_mode: 'exclude', tag_names: %w[banned])
    assert_equal [@couple, @single].map(&:id).sort, selection.result.pluck(:id).sort,
                 'A membership stays in the report when any member passes the tag filter'
    assert_equal [@bob], selection.members_of(@couple),
                 'Only members passing the tag filter should be named; check members_of in app/models/reports/selection.rb'
  end

  test "members_of applies the members and period filters to people" do
    assert_equal [@alice], Reports::Selection.new(Membership, with_members: [@alice.id.to_s]).members_of(@couple)
    assert_empty Reports::Selection.new(Membership, in_membership_periods: [@periods[:expired].id.to_s]).members_of(@couple),
                 'People with no membership in the chosen period should not be named'
  end
end
