class AddressType < ApplicationRecord
  include LookupValue

  USE_NOUN = 'address'.freeze

  has_many :addresses

  def self.uses_by_id
    Address.unscoped.where.not(address_type_id: nil).group(:address_type_id).count
  end

  def to_s
    self.name
  end
end
