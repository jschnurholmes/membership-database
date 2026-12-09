class MembershipPeriod < ApplicationRecord
  # Ransack configuration
  def self.ransackable_attributes(auth_object = nil)
    %w[id effective_date expiration_date created_at updated_at]
  end

  def self.ransackable_associations(auth_object = nil)
    %w[membership_records memberships]
  end

  # Relationships
  has_many :membership_records, dependent: :restrict_with_error
  has_many :memberships, through: :membership_records

  validates :effective_date, :expiration_date, presence: true
  validates :expiration_date, comparison: { greater_than: :effective_date, message: 'must be after the effective date' },
                              if: -> { effective_date.present? && expiration_date.present? }
  validates :effective_date, uniqueness: { scope: :expiration_date,
                                           message: ->(period, _data) { "and expiration date match an existing membership period (#{period})" } },
                             if: -> { effective_date.present? && expiration_date.present? }

  FORMAT_STRING =  I18n.t('date_format')

  def to_s
    "#{effective_date.strftime(FORMAT_STRING)} - #{expiration_date.strftime(FORMAT_STRING)}"
  end

  def expired?(today = Organization.today)
    expiration_date_in_database.present? && expiration_date_in_database < today
  end

  def self.latest
    MembershipPeriod.order(expiration_date: :desc).first
  end
end
