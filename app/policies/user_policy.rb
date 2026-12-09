class UserPolicy < ApplicationPolicy
  def index?
    admin_or_manager?
  end

  def create?
    admin_or_manager?
  end

  def update?
    return false unless admin_or_manager?

    user.admin? || !record.admin?
  end

  def resend_invitation?
    update? && record.invitation_pending? && !record.deactivated?
  end

  def deactivate?
    update? && record != user && !record.deactivated?
  end

  def reactivate?
    update? && record.deactivated?
  end

  def set_password?
    user.present? && user.admin? && record != user
  end

  def destroy?
    user.present? && user.admin? && record != user && record.deactivated?
  end

  def assignable_roles
    return [] unless admin_or_manager?
    return [] if record.persisted? && (record == user || !update?)

    user.admin? ? User.roles.keys : %w[manager viewer]
  end
end
