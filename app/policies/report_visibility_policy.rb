class ReportVisibilityPolicy < ApplicationPolicy
  def update?
    admin_or_manager?
  end
end
