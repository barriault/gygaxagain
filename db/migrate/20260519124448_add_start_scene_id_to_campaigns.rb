class AddStartSceneIdToCampaigns < ActiveRecord::Migration[8.1]
  def change
    add_reference :campaigns, :start_scene,
                  null: true,
                  foreign_key: { to_table: :scenes, on_delete: :nullify }
  end
end
