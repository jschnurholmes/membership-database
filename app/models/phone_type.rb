class PhoneType < ApplicationRecord
  include LookupValue

  USE_NOUN = 'phone number'.freeze

  # Relationships
  has_many :numbers, class_name: 'PhoneNumber', foreign_key: :type_id

  def self.uses_by_id
    PhoneNumber.unscoped.where.not(type_id: nil).group(:type_id).count
  end

  def to_s
    self.name
  end
end
