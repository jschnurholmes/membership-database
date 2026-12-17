module ApplicationHelper

  # def link_to_function(name, *args, &block)
  #   html_options = args.extract_options!.symbolize_keys
  #
  #   function = block_given? ? update_page(&block) : args[0] || ''
  #   onclick = "#{"#{html_options[:onclick]}; " if html_options[:onclick]}#{function}; return false;"
  #   href = html_options[:href] || '#'
  #
  #   content_tag(:a, name, html_options.merge(:href => href, :onclick => onclick))
  # end

  def link_to_add_fields(f, association, label, &block)
    new_object = f.object.send(association).klass.new
    id = new_object.object_id
    fields = f.fields_for(association, new_object, child_index: id) do |builder|
      render(association.to_s, f: builder)
    end
    link_to('#', {:class => 'btn btn-info btn-sm add_fields', 'aria-label' => label,
                 :data => {:id => id, :fields => fields.gsub("\n", '')}}, :remote => true,
            &block)
  end

  def nav_section_active?(section)
    controller_name == section
  end

  def nav_link(label, path, section)
    active = nav_section_active?(section)
    link_to label, path, class: class_names('nav-link', active: active), aria: { current: ('page' if active) }
  end

  def tag_color_styles
    Rails.cache.fetch("tag_color_styles") do
      safe_tags = Tag.where.not(color: nil).order(:priority).select do |tag|
        tag.name.to_s.match?(Tag::NAME_FORMAT) && tag.color.to_s.match?(Tag::COLOR_FORMAT)
      end
      safe_tags.map do |tag|
        <<~CSS
          .person-tag-#{tag.name}, .person-tag-#{tag.name} td {
            background-color: ##{tag.color};
          }
        CSS
      end.join
    end.html_safe
  end

  def tag_text_class(tag)
    return unless tag.color.to_s.match?(Tag::COLOR_FORMAT)

    hex = tag.color.length == 3 ? tag.color.chars.map { |c| c * 2 }.join : tag.color
    red, green, blue = hex.scan(/../).map do |pair|
      channel = pair.hex / 255.0
      channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055)**2.4
    end
    luminance = 0.2126 * red + 0.7152 * green + 0.0722 * blue
    luminance > 0.179 ? 'text-dark' : 'text-white'
  end
end
