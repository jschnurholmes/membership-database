module Admin
  class EmailTypesController < LookupListsController
    private

    def model
      EmailType
    end
  end
end
