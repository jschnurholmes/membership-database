module Reports
  class DefinitionPolicy < ApplicationPolicy
    def index?
      signed_in?
    end

    def show?
      signed_in? && record.visible_to?(user.role)
    end
  end
end
