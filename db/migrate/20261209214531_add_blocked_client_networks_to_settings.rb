class AddBlockedClientNetworksToSettings < ActiveRecord::Migration[8.1]
  def change
    add_column :settings, :blocked_client_networks, :text, default: "", null: false
  end
end
