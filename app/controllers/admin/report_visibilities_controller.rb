module Admin
  class ReportVisibilitiesController < BaseController
    def edit
      authorize :report_visibility, :update?
      @reports  = Reports::Definition.all
      @roles    = User.roles.keys
      @settings = ReportVisibility.settings
    end

    def update
      authorize :report_visibility, :update?

      ReportVisibility.transaction do
        Reports::Definition.all.each do |report|
          User.roles.keys.each do |role|
            row = ReportVisibility.find_or_initialize_by(report_key: report.key.to_s, role: role)
            row.update!(visible: params.dig(:visibility, report.key.to_s, role) == '1')
          end
        end
      end

      redirect_to edit_admin_report_visibility_path, notice: 'Report visibility was saved.'
    end
  end
end
