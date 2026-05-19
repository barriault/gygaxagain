class CascadeSceneAuditsOnLlmCallDestroy < ActiveRecord::Migration[8.1]
  def change
    reversible do |dir|
      dir.up do
        remove_foreign_key :scene_audits, :llm_calls
        add_foreign_key    :scene_audits, :llm_calls, on_delete: :cascade
      end
      dir.down do
        remove_foreign_key :scene_audits, :llm_calls
        add_foreign_key    :scene_audits, :llm_calls, on_delete: :restrict
      end
    end
  end
end
