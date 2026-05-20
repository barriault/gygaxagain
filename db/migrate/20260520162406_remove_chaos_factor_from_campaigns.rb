class RemoveChaosFactorFromCampaigns < ActiveRecord::Migration[8.0]
  def change
    remove_column :campaigns, :chaos_factor, :integer, default: 5, null: false
  end
end
