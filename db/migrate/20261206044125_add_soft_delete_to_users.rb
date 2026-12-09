class AddSoftDeleteToUsers < ActiveRecord::Migration[7.2]
  def change
    add_column :users, :discarded_at, :datetime
    add_index :users, :discarded_at

    add_column :users, :undeleted_email, :virtual, type: :string, as: 'IF(discarded_at IS NULL, email, NULL)', stored: true
    add_index :users, :undeleted_email, unique: true

    remove_index :users, column: :email, unique: true, name: 'index_users_on_email'
    add_index :users, :email
  end
end
