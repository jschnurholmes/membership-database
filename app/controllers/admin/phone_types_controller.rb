module Admin
  class PhoneTypesController < LookupListsController
    private

    def model
      PhoneType
    end
  end
end
