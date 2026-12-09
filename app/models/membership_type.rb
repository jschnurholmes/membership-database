class MembershipType < ApplicationRecord
  # Behaviors
  include SoftDeletable

  DELETED_FILTER_VALUE = 'deleted'.freeze
  DELETED_LABEL = '(deleted type)'.freeze

  # Ransack configuration
  def self.ransackable_attributes(auth_object = nil)
    %w[id name created_at updated_at]
  end

  def self.ransackable_associations(auth_object = nil)
    %w[memberships]
  end

  # Relationships
  has_many :memberships

  normalizes :name, with: ->(name) { name.strip }

  validates :name, presence: true
  validate  :name_not_taken
  validates :cost, presence: true, numericality: { greater_than_or_equal_to: 0 }

  def self.deleted
    with_discarded.discarded
  end

  def self.selectable(current = nil)
    types = all.to_a
    types << current if current&.discarded?
    types
  end

  def self.ids_for_filter(values)
    values = values.flatten.map(&:to_s)
    ids = values - [DELETED_FILTER_VALUE]
    ids += deleted.ids.map(&:to_s) if values.include?(DELETED_FILTER_VALUE)
    ids
  end

  def self.deleted_in_use?
    Membership.where(membership_type_id: deleted.select(:id)).exists?
  end

  def to_s
    name
  end

  def label
    discarded? ? "#{name} #{DELETED_LABEL}" : name
  end

  private

  def name_not_taken
    return if name.blank?

    match = MembershipType.with_discarded.where.not(id: id).where('LOWER(name) = ?', name.downcase).first
    return if match.nil?

    if match.discarded?
      errors.add(:name, "matches the deleted type #{match.name}; restore it instead of adding a new one")
    else
      errors.add(:name, 'is already used by another membership type')
    end
  end
end
