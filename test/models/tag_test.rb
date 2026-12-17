require 'test_helper'

class TagTest < ActiveSupport::TestCase
  test "names may contain letters, digits, hyphens, and underscores only" do
    %w[vip VIP-2 a_b 9].each { |name| assert Tag.new(name: name).valid?, "#{name} should be a valid tag name" }

    ['has space', 'semi;colon', 'a.b', 'café', 'x}'].each do |name|
      tag = Tag.new(name: name)
      assert_not tag.valid?, "#{name.inspect} would be unsafe in a CSS class and should be rejected"
      assert_includes tag.errors[:name], 'can only contain letters, digits, hyphens, and underscores'
    end
  end

  test "the name is stripped, required, and unique ignoring case" do
    assert_equal 'vip', Tag.create!(name: ' vip ').name
    assert_not Tag.new(name: '').valid?
    assert_not Tag.new(name: 'VIP').valid?
  end

  test "colors are three or six hex digits, and a leading # is dropped" do
    assert_equal 'ff0000', Tag.new(name: 'a', color: '#ff0000').color
    assert_equal 'ABC', Tag.new(name: 'b', color: ' #ABC ').color

    %w[ff0000 abc].each { |color| assert Tag.new(name: 'c', color: color).valid? }
    %w[abcd ggg 12345 1234567].each do |color|
      tag = Tag.new(name: 'c', color: color)
      assert_not tag.valid?, "#{color} should not be a valid tag color"
      assert_includes tag.errors[:color], 'must be a 3- or 6-digit hex color'
    end
  end

  test "a blank color becomes nil and is valid" do
    ['', '   ', '#'].each do |blank|
      tag = Tag.new(name: 'a', color: blank)
      assert_nil tag.color
      assert tag.valid?
    end
  end

  test "priority must be a whole number or blank" do
    assert Tag.new(name: 'a', priority: 3).valid?
    assert Tag.new(name: 'a', priority: nil).valid?
    assert_not Tag.new(name: 'a', priority: 1.5).valid?
  end

  test "a tag that a report excludes by default cannot be renamed" do
    tag = create_tag(name: 'banned')
    tag.name = 'blocked'

    assert_not tag.valid?
    assert_equal ["can't be changed, because the Address List, Email List, and Member List reports exclude banned by default"],
                 tag.errors[:name]
  end

  test "an ordinary tag can be renamed" do
    tag = create_tag(name: 'vip')
    assert tag.update(name: 'friend')
  end

  test "a report-default tag can still change color and priority" do
    tag = create_tag(name: 'deceased')
    assert tag.update(color: '000000', priority: 4)
  end

  test "a tag that a report excludes by default cannot be deleted" do
    tag = create_tag(name: 'deceased')

    assert_not tag.destroy
    assert_equal ["deceased can't be deleted, because the Address List, Email List, and Member List reports exclude it by default"],
                 tag.errors.full_messages
    assert Tag.exists?(tag.id)
  end

  test "a tag that people have cannot be deleted and says how many" do
    tag = create_tag(name: 'vip')
    create_person.tags << tag
    assert_not tag.destroy
    assert_equal ["vip can't be deleted, because 1 person still has it"], tag.errors.full_messages

    create_person.tags << tag
    tag = Tag.find(tag.id)
    tag.destroy
    assert_equal ["vip can't be deleted, because 2 people still have it"], tag.errors.full_messages
  end

  test "a tag held only by deleted people cannot be deleted and the message counts them" do
    tag = create_tag(name: 'vip')
    person = create_person
    person.tags << tag
    person.discard

    assert_not tag.deletable?
    assert_not tag.destroy
    assert_equal ["vip can't be deleted, because 1 person still has it"], tag.errors.full_messages

    other = create_person
    other.tags << tag
    other.discard
    tag = Tag.find(tag.id)
    tag.destroy
    assert_equal ["vip can't be deleted, because 2 people still have it"], tag.errors.full_messages
  end

  test "an unused tag can be deleted" do
    tag = create_tag(name: 'vip')
    assert tag.destroy
    assert_not Tag.exists?(tag.id)
  end
end
