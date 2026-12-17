module LookupValue
  extend ActiveSupport::Concern

  included do
    normalizes :name, with: ->(name) { name.strip }

    validates :name, presence: true, uniqueness: { case_sensitive: false }

    before_destroy :ensure_unused
  end

  def uses_count
    self.class.uses_by_id.fetch(id, 0)
  end

  private

  def ensure_unused
    count = uses_count
    return if count.zero?

    errors.add(:base, "#{name} can't be deleted, because #{count} #{self.class::USE_NOUN.pluralize(count)} still #{count == 1 ? 'uses' : 'use'} it")
    throw :abort
  end
end
