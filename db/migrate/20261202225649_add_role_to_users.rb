class AddRoleToUsers < ActiveRecord::Migration[7.2]
  def change
    add_column :users, :role, :string, null: false, default: 'manager'
    change_column_default :users, :role, from: 'manager', to: nil
  end
end
