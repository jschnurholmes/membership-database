class MailingPreference < ApplicationRecord
  include LookupValue

  USE_NOUN = 'membership'.freeze

  has_many :memberships

  def self.uses_by_id
    Membership.unscoped.where.not(mailing_preference_id: nil).group(:mailing_preference_id).count
  end

  def to_s
    name
  end
end
