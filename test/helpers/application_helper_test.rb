require 'test_helper'

class ApplicationHelperTest < ActionView::TestCase
  setup do
    @original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
  end

  teardown { Rails.cache = @original_cache }

  test "tag_text_class picks dark text on a light color and white text on a dark one" do
    assert_equal 'text-dark', tag_text_class(Tag.new(color: 'ffff00'))
    assert_equal 'text-white', tag_text_class(Tag.new(color: '003366'))
  end

  test "tag_text_class uses the text color with the higher WCAG contrast on mid-tones" do
    assert_equal 'text-dark', tag_text_class(Tag.new(color: 'ff0000'))
    assert_equal 'text-dark', tag_text_class(Tag.new(color: '0f9d58'))
    assert_equal 'text-white', tag_text_class(Tag.new(color: '000080'))
  end

  test "tag_text_class expands a 3-digit color before judging it" do
    assert_equal 'text-dark', tag_text_class(Tag.new(color: 'f80'))
    assert_equal 'text-white', tag_text_class(Tag.new(color: '008'))
  end

  test "tag_text_class returns nothing for a blank or invalid color" do
    assert_nil tag_text_class(Tag.new(color: nil))
    assert_nil tag_text_class(Tag.new(color: ''))
    assert_nil tag_text_class(Tag.new(color: 'zzzzzz'))
  end

  test "tag_color_styles emits a rule for each colored tag" do
    create_tag(name: 'vip', color: 'ff0000')
    create_tag(name: 'plain')

    css = tag_color_styles
    assert_includes css, '.person-tag-vip, .person-tag-vip td'
    assert_includes css, 'background-color: #ff0000;'
    assert_not_includes css, 'plain', 'tags without a color must not get a rule'
  end

  test "tag_color_styles skips tags whose name or color is not safe to put in CSS" do
    create_tag(name: 'good', color: '00ff00')
    create_tag(name: 'badname', color: '111111').update_columns(name: 'x}body{display:none')
    create_tag(name: 'badcolor', color: '222222').update_columns(color: 'red;}body{display:none')

    css = tag_color_styles
    assert_includes css, 'person-tag-good'
    assert_not_includes css, 'display:none', 'unsafe tag data reached the page stylesheet; check the filter in tag_color_styles'
    assert_not_includes css, 'badcolor'
  end

  test "tag_color_styles puts higher priority tags later so their color wins" do
    create_tag(name: 'high', color: 'ff0000', priority: 10)
    create_tag(name: 'low', color: '0000ff', priority: 1)
    create_tag(name: 'mid', color: '00ff00', priority: 5)

    css = tag_color_styles
    assert css.index('person-tag-low') < css.index('person-tag-mid'), 'low priority should come before mid'
    assert css.index('person-tag-mid') < css.index('person-tag-high'), 'high priority should come last so it overrides'
  end

  test "saving or deleting a tag clears the cached styles" do
    tag = create_tag(name: 'vip', color: 'ff0000')
    assert_includes tag_color_styles, '#ff0000'

    tag.update!(color: '00ff00')
    assert_includes tag_color_styles, '#00ff00'
    assert_not_includes tag_color_styles, '#ff0000', 'a recolored tag still shows the old color; check the after_commit cache bust in Tag'

    create_tag(name: 'new', color: '123456')
    assert_includes tag_color_styles, 'person-tag-new'

    tag.destroy
    assert_not_includes tag_color_styles, 'person-tag-vip'
  end

  test "tag_color_styles is served from the cache between changes" do
    create_tag(name: 'vip', color: 'ff0000')
    tag_color_styles
    Tag.where(name: 'vip').update_all(color: '00ff00')

    assert_includes tag_color_styles, '#ff0000'
  end
end
