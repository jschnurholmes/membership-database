class MembershipTypePolicy < ApplicationPolicy
  def index?
    admin_or_manager?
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

  def restore?
    admin_or_manager?
  end
end
