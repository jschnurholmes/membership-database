class CreateReportVisibilities < ActiveRecord::Migration[7.2]
  class MigrationReportVisibility < ActiveRecord::Base
    self.table_name = 'report_visibilities'
  end

  REPORTS_AT_CREATION = %w[address_list email_list member_directory member_list membership_cards].freeze
  ROLES_AT_CREATION   = %w[admin manager viewer].freeze

  def up
    create_table :report_visibilities do |t|
      t.string  :report_key, null: false
      t.string  :role, null: false
      t.boolean :visible, null: false
      t.timestamps
    end
    add_index :report_visibilities, [:report_key, :role], unique: true

    now = Time.current
    rows = REPORTS_AT_CREATION.product(ROLES_AT_CREATION).map do |report_key, role|
      { report_key: report_key, role: role, visible: true, created_at: now, updated_at: now }
    end
    MigrationReportVisibility.insert_all!(rows)
  end

  def down
    drop_table :report_visibilities
  end
end
