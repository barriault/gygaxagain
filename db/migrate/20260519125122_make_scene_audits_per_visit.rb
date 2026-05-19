class MakeSceneAuditsPerVisit < ActiveRecord::Migration[8.1]
  def change
    add_reference :scene_audits, :scene_transition_event,
                  null: true,
                  foreign_key: { to_table: :events, on_delete: :nullify }

    remove_index :scene_audits, :scene_id
    add_index :scene_audits, [ :scene_id, :created_at ]
    add_index :scene_audits, :scene_transition_event_id,
              unique: true, where: "scene_transition_event_id IS NOT NULL",
              name: "index_scene_audits_on_transition_event_id_unique"
  end
end
