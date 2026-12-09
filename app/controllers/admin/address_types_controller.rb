module Admin
  class AddressTypesController < LookupListsController
    private

    def model
      AddressType
    end
  end
end
