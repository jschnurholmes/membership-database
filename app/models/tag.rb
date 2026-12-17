class Tag < ApplicationRecord
  NAME_FORMAT  = /\A[A-Za-z0-9_-]+\z/
  COLOR_FORMAT = /\A(\h{3}|\h{6})\z/

  has_and_belongs_to_many :people

  after_commit -> { Rails.cache.delete("tag_color_styles") }

  normalizes :name, with: ->(name) { name.strip }
  normalizes :color, with: ->(color) { color.strip.delete_prefix('#').presence }

  validates :name, presence: true,
                   format: { with: NAME_FORMAT, message: 'can only contain letters, digits, hyphens, and underscores' },
                   uniqueness: { case_sensitive: false }
  validates :color, format: { with: COLOR_FORMAT, message: 'must be a 3- or 6-digit hex color' }, allow_nil: true
  validates :priority, numericality: { only_integer: true }, allow_nil: true
  validate :keeps_report_default_name, on: :update

  before_destroy :ensure_deletable

  def reports_using_name
    Reports::Definition.labels_defaulting_to_tag(name_in_database || name)
  end

  def deletable?
    holders_count.zero? && reports_using_name.empty?
  end

  def color_for_input
    return '#ffffff' if color.blank?

    "##{color.length == 3 ? color.chars.map { |c| c * 2 }.join : color}"
  end

  private

  def holders_count
    people.unscope(where: :discarded_at).count
  end

  def keeps_report_default_name
    return unless name_changed?

    reports = Reports::Definition.labels_defaulting_to_tag(name_was)
    return if reports.empty?

    errors.add(:name, "can't be changed, because the #{reports.to_sentence} #{reports.one? ? 'report excludes' : 'reports exclude'} #{name_was} by default")
  end

  def ensure_deletable
    return if deletable?

    count = holders_count
    reason = count.positive? ? "#{count} #{'person'.pluralize(count)} still #{count == 1 ? 'has' : 'have'} it" : "the #{reports_using_name.to_sentence} #{reports_using_name.one? ? 'report excludes' : 'reports exclude'} it by default"
    errors.add(:base, "#{name} can't be deleted, because #{reason}")
    throw :abort
  end
end
