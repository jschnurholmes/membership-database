class DeleteBlankAddresses < ActiveRecord::Migration[7.2]
  BLANK = "COALESCE(%s, '') REGEXP '^[[:space:]]*$'".freeze

  def up
    conditions = %w[line_1 line_2 city zip_code].map { |column| format(BLANK, column) }
    execute "DELETE FROM addresses WHERE #{conditions.join(' AND ')}"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
