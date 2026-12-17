require 'test_helper'

class Reports::MembershipCardsTest < ActionDispatch::IntegrationTest

  setup do
    @periods = create_current_periods
    banned = create_tag(name: 'banned')

    @alice = create_person(first_name: 'Alice', last_name: 'Avery')
    @bob = create_person(first_name: 'Bob', last_name: 'Brown', preferred_name: 'Bobby', tags: [banned])
    gus = create_person(first_name: 'Gus', last_name: 'Gone')
    create_membership(members: [@alice, @bob, gus], periods: [@periods[:previous], @periods[:latest]])
    create_membership(members: [@alice], periods: [@periods[:expired]])
    gus.destroy

    @carol = create_person(first_name: 'Carol', last_name: 'Cole')
    create_membership(members: [@carol], periods: [@periods[:expired]])

    sign_in create_user(role: 'manager')
  end

  test "prints one card per member active on the date, with the latest expiration date" do
    post reports_membership_cards_path, params: { q: { tag_mode: 'include', active_on: '2026-06-15' } }

    assert_response :success
    assert_equal [['Alice Avery', '2027-08-31'], ['Bobby', '2027-08-31']], cards.sort,
                 'Expected one card per active undeleted person, even with several memberships; check ' \
                 'app/views/reports/_membership_card.html.haml'
  end

  test "the tag and active-on filters narrow the cards" do
    get reports_membership_cards_path, params: { q: { tag_mode: 'exclude', tag_names: %w[banned], active_on: '2026-06-15' } }
    assert_equal [['Alice Avery', '2027-08-31']], cards
  end

  test "chosen members are exactly who gets cards, whatever the other filters" do
    post reports_membership_cards_path,
         params: { q: { tag_mode: 'exclude', tag_names: %w[banned], active_on: '2025-04-15',
                        with_members: [@carol.id.to_s, @bob.id.to_s] } }

    assert_response :success
    assert_equal [['Bobby', '2027-08-31'], ['Carol Cole', '2025-08-31']], cards.sort,
                 'Bob is banned and was not active on 2025-04-15, but was chosen, so he gets a card and Alice does not; ' \
                 'check normalize in app/models/reports/selection.rb'
  end

  test "a chosen member whose membership has lapsed gets a card with the past expiration date" do
    post reports_membership_cards_path, params: { q: { tag_mode: 'include', active_on: '2026-06-15', with_members: [@carol.id.to_s] } }

    assert_response :success
    assert_equal [['Carol Cole', '2025-08-31']], cards
  end

  test "with Active On left blank, cards print for everyone with a membership and skip everyone else" do
    create_person(first_name: 'Erin', last_name: 'Ezra')

    post reports_membership_cards_path, params: { q: { tag_mode: 'include', active_on: '' } }

    assert_response :success
    assert_equal ['Alice Avery', 'Bobby', 'Carol Cole'], cards.map(&:first).sort,
                 'Only people with a membership belong on cards, whatever the filters; check the :membership_cards ' \
                 'scope in app/models/reports/definition.rb'
  end

  test "a person whose only membership is deleted gets no card, even when chosen" do
    dana = create_person(first_name: 'Dana', last_name: 'Dale')
    membership = create_membership(members: [dana], periods: [@periods[:latest]])
    membership.destroy

    post reports_membership_cards_path, params: { q: { tag_mode: 'include', active_on: '', with_members: [dana.id.to_s, @carol.id.to_s] } }

    assert_response :success
    assert_equal [['Carol Cole', '2025-08-31']], cards
  end

  test "choosing someone with no membership prints no card for them" do
    erin = create_person(first_name: 'Erin', last_name: 'Ezra')

    post reports_membership_cards_path, params: { q: { tag_mode: 'include', active_on: '', with_members: [erin.id.to_s] } }

    assert_response :success
    assert_empty cards
  end

  test "the member checklist lists only people with a membership" do
    create_person(first_name: 'Erin', last_name: 'Ezra')
    dana = create_person(first_name: 'Dana', last_name: 'Dale')
    create_membership(members: [dana], periods: [@periods[:latest]]).destroy

    get report_filter_members_path(report: 'membership_cards'), params: { q: { tag_mode: 'include', active_on: '' } }

    assert_response :success
    names = css_select('label').map { |label| label.text.strip }
    assert_equal ['Avery, Alice', 'Brown, Bob', 'Cole, Carol'], names.sort,
                 'The checklist should match who can appear on cards; check member_filter_people in app/helpers/reports_helper.rb'
  end

  private

  def cards
    css_select('.card').map { |card| [card.at_css('.member-name').text.strip, card.at_css('.expiration-date').text.strip] }
  end
end
