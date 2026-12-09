module Admin
  class MailingPreferencesController < LookupListsController
    private

    def model
      MailingPreference
    end
  end
end
