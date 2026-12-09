class State < ApplicationRecord
  include LookupValue

  USE_NOUN = 'address'.freeze

  attr_accessor :confirm_shared_abbreviation

  has_many :addresses

  normalizes :abbreviation, with: ->(abbreviation) { abbreviation.strip.upcase }

  validates :abbreviation, presence: true, format: { with: /\A[A-Z]{2}\z/, message: 'must be two letters' }
  validate :shared_abbreviation_confirmed, if: -> { abbreviation.present? && (new_record? || will_save_change_to_abbreviation?) }

  def self.uses_by_id
    Address.unscoped.where.not(state_id: nil).group(:state_id).count
  end

  def states_sharing_abbreviation
    State.where(abbreviation: abbreviation).where.not(id: id).order(:name).pluck(:name)
  end

  def shared_abbreviation_needs_confirmation?
    @shared_abbreviation_needs_confirmation == true
  end

  def to_s
    self.name
  end

  private

  def shared_abbreviation_confirmed
    others = states_sharing_abbreviation
    return if others.empty? || ActiveModel::Type::Boolean.new.cast(confirm_shared_abbreviation)

    @shared_abbreviation_needs_confirmation = true
    errors.add(:abbreviation, "#{abbreviation} is also used by #{others.to_sentence}. To use it anyway, tick the confirmation box and save again")
  end
end
