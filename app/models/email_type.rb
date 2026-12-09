class EmailType < ApplicationRecord
  include LookupValue

  USE_NOUN = 'email address'.freeze

  # Relationships
  has_many :email_addresses, foreign_key: :type_id

  def self.uses_by_id
    EmailAddress.unscoped.where.not(type_id: nil).group(:type_id).count
  end

  def to_s
    self.name
  end
end
