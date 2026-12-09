class User < ApplicationRecord
  include SoftDeletable

  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable and :omniauthable
  devise :database_authenticatable, #:registerable,
         :recoverable, :rememberable, :trackable

  enum :role, { admin: 'admin', manager: 'manager', viewer: 'viewer' }, validate: true

  validates :email, presence: true
  validates :email, uniqueness: { case_sensitive: true, conditions: -> { where(discarded_at: nil) } },
                    allow_blank: true, if: :will_save_change_to_email?
  validates :email, format: { with: Devise.email_regexp }, allow_blank: true, if: :will_save_change_to_email?
  validates :password, presence: true, confirmation: true, if: :password_required?
  validates :password, length: { within: Devise.password_length }, allow_blank: true

  validate :keeps_an_admin, on: :update

  def send_invitation
    raw, enc = Devise.token_generator.generate(self.class, :reset_password_token)
    self.reset_password_token   = enc
    self.reset_password_sent_at = Time.now.utc
    self.invitation_pending     = true
    save(validate: false)

    begin
      Devise.mailer.reset_password_instructions(self, raw,
                                                template_name: 'invitation_instructions',
                                                subject: 'Your CD*NY Membership Database account').deliver_now
    rescue StandardError => e
      Rails.logger.error("Invitation email to #{email} failed: #{e.class}: #{e.message}")
      return false
    end

    update_column(:invitation_pending, false)
    true
  end

  def deactivated?
    deactivated_at.present?
  end

  def active_for_authentication?
    super && !deactivated?
  end

  def inactive_message
    deactivated? ? :deactivated : super
  end

  def send_password_change_notification
    super
  rescue StandardError => e
    Rails.logger.error("Password change email to #{email} failed: #{e.class}: #{e.message}")
  end

  private

  def password_required?
    !persisted? || !password.nil? || !password_confirmation.nil?
  end

  def keeps_an_admin
    demoted     = role_changed? && role_was == 'admin'
    deactivated = admin? && deactivated_at_changed? && deactivated_at_was.nil? && deactivated_at.present?
    return unless demoted || deactivated
    return if User.where(role: 'admin', deactivated_at: nil).where.not(id: id).exists?

    errors.add(:base, "#{email_was} is the only active admin, so they can't be demoted or deactivated")
  end
end
