module Admin
  class StatesController < LookupListsController
    private

    def model
      State
    end

    def list_columns
      [:name, :abbreviation]
    end

    def form_fields
      [:name, :abbreviation]
    end

    def permitted_fields
      [:name, :abbreviation, :confirm_shared_abbreviation]
    end
  end
end
