class MembershipPolicy < ApplicationPolicy
  def index?
    signed_in?
  end

  def show?
    signed_in?
  end

  def create?
    admin_or_manager?
  end

  def update?
    admin_or_manager?
  end

  def destroy?
    admin_or_manager?
  end

  def renew?
    admin_or_manager?
  end
end
