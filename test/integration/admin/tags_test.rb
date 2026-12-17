require 'test_helper'

class Admin::TagsTest < ActionDispatch::IntegrationTest
  setup { sign_in create_user(role: 'admin') }

  def row_for(name)
    css_select('tbody tr').find { |row| row.css('td').first.text.strip.start_with?(name) } || flunk("no row for #{name}")
  end

  test "the list shows color, priority, and the number of people with each tag" do
    tag = create_tag(name: 'vip', color: 'ff0000', priority: 3)
    2.times { create_person.tags << tag }
    create_tag(name: 'plain')

    get admin_tags_path

    assert_response :success
    cells = row_for('vip').css('td').map { |c| c.text.strip }
    assert_equal ['vip', '#ff0000', '3', '2'], cells[0..3]
    assert_equal 'None', row_for('plain').css('td')[1].text.strip
  end

  test "Delete is offered only for tags nobody has and no report defaults to" do
    used = create_tag(name: 'vip')
    create_person.tags << used
    create_tag(name: 'unused')
    create_tag(name: 'banned')

    get admin_tags_path

    assert_select row_for('unused'), 'form[action=?]', admin_tag_path(Tag.find_by!(name: 'unused'))
    assert_select row_for('vip'), 'form[method=post] input[name=_method][value=delete]', count: 0
    banned = row_for('banned')
    assert_includes banned.text, 'Report default'
    assert_select banned, 'input[name=_method][value=delete]', count: 0
  end

  test "a tag held only by deleted people shows 1 person and offers no Delete" do
    tag = create_tag(name: 'vip')
    person = create_person
    person.tags << tag
    person.discard

    get admin_tags_path

    row = row_for('vip')
    assert_equal '1', row.css('td')[3].text.strip, 'the People column counts deleted people, since they keep the tag if restored'
    assert_select row, 'input[name=_method][value=delete]', 0
  end

  test "deleting a tag held only by deleted people is refused" do
    tag = create_tag(name: 'vip')
    person = create_person
    person.tags << tag
    person.discard

    delete admin_tag_path(tag)

    assert_redirected_to admin_tags_path
    assert_equal "vip can't be deleted, because 1 person still has it", flash[:alert]
    assert Tag.exists?(tag.id)
    assert_equal [person.id], Person.unscoped.joins(:tags).where(tags: { id: tag.id }).pluck(:id)
  end

  test "creating a tag with the color box ticked saves the color without the hash" do
    post admin_tags_path, params: { tag: { name: 'vip', colored: '1', color: '#ff0000', priority: '2' } }

    assert_redirected_to admin_tags_path
    tag = Tag.find_by!(name: 'vip')
    assert_equal 'ff0000', tag.color
    assert_equal 2, tag.priority
    assert_equal 'Tag vip was created.', flash[:notice]
  end

  test "creating a tag with the color box unticked saves no color even though the color field is submitted" do
    post admin_tags_path, params: { tag: { name: 'vip', color: '#ffffff' } }

    assert_nil Tag.find_by!(name: 'vip').color
  end

  test "unticking the color box on an existing tag clears its color" do
    tag = create_tag(name: 'vip', color: 'ff0000')

    patch admin_tag_path(tag), params: { tag: { name: 'vip', color: '#ff0000' } }

    assert_redirected_to admin_tags_path
    assert_nil tag.reload.color
  end

  test "the edit form ticks the color box only for colored tags" do
    colored = create_tag(name: 'vip', color: 'f00')
    plain = create_tag(name: 'plain')

    get edit_admin_tag_path(colored)
    assert_select 'input#tag_colored[checked]'
    assert_select 'input[type=color][value=?]', '#ff0000'

    get edit_admin_tag_path(plain)
    assert_select 'input#tag_colored[checked]', count: 0
  end

  test "an invalid name is refused with the message" do
    post admin_tags_path, params: { tag: { name: 'has space' } }

    assert_response :unprocessable_entity
    assert_select '.alert-danger li', text: 'Name can only contain letters, digits, hyphens, and underscores'
  end

  test "renaming a report-default tag is refused and the form says why" do
    tag = create_tag(name: 'banned')

    patch admin_tag_path(tag), params: { tag: { name: 'blocked' } }

    assert_response :unprocessable_entity
    assert_select '.alert-danger li', text: /Name can't be changed, because the Address List, Email List, and Member List reports exclude banned by default/
    assert_equal 'banned', tag.reload.name
  end

  test "the edit form makes a report-default tag's name read-only" do
    get edit_admin_tag_path(create_tag(name: 'deceased'))

    assert_select 'input[name=?][readonly]', 'tag[name]'
    assert_select '#tag-name-help', text: /can't be changed/
  end

  test "deleting a tag people have is refused with a count" do
    tag = create_tag(name: 'vip')
    create_person.tags << tag
    create_person.tags << tag

    delete admin_tag_path(tag)

    assert_redirected_to admin_tags_path
    assert_equal "vip can't be deleted, because 2 people still have it", flash[:alert]
    assert Tag.exists?(tag.id)
  end

  test "deleting a report-default tag is refused" do
    tag = create_tag(name: 'banned')

    delete admin_tag_path(tag)

    assert_redirected_to admin_tags_path
    assert_match(/reports exclude it by default/, flash[:alert])
    assert Tag.exists?(tag.id)
  end

  test "deleting an unused tag" do
    tag = create_tag(name: 'vip')

    delete admin_tag_path(tag)

    assert_redirected_to admin_tags_path
    assert_equal 'Tag vip was deleted.', flash[:notice]
    assert_not Tag.exists?(tag.id)
  end
end
