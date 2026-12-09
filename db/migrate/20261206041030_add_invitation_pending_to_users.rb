class AddInvitationPendingToUsers < ActiveRecord::Migration[7.2]
  def change
    add_column :users, :invitation_pending, :boolean, null: false, default: false
  end
end
