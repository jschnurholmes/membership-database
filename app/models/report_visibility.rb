class ReportVisibility < ApplicationRecord
  validates :report_key, presence: true
  validates :role, inclusion: { in: User.roles.keys }, uniqueness: { scope: :report_key }
  validates :visible, inclusion: { in: [true, false] }

  def self.settings
    pluck(:report_key, :role, :visible).each_with_object({}) do |(report_key, role, visible), settings|
      (settings[report_key] ||= {})[role] = visible
    end
  end
end
