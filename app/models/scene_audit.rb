# == Schema Information
#
# Table name: scene_audits
#
#  id                        :bigint           not null, primary key
#  result                    :jsonb            not null
#  verdict                   :string           not null
#  created_at                :datetime         not null
#  updated_at                :datetime         not null
#  llm_call_id               :bigint           not null
#  scene_id                  :bigint           not null
#  scene_transition_event_id :bigint
#
# Indexes
#
#  index_scene_audits_on_llm_call_id                 (llm_call_id)
#  index_scene_audits_on_scene_id_and_created_at     (scene_id,created_at)
#  index_scene_audits_on_scene_transition_event_id   (scene_transition_event_id)
#  index_scene_audits_on_transition_event_id_unique  (scene_transition_event_id) UNIQUE WHERE (scene_transition_event_id IS NOT NULL)
#  index_scene_audits_on_verdict                     (verdict)
#
# Foreign Keys
#
#  fk_rails_...  (llm_call_id => llm_calls.id) ON DELETE => restrict
#  fk_rails_...  (scene_id => scenes.id) ON DELETE => cascade
#  fk_rails_...  (scene_transition_event_id => events.id) ON DELETE => nullify
#
class SceneAudit < ApplicationRecord
  belongs_to :scene
  belongs_to :llm_call
  belongs_to :scene_transition_event, class_name: "Event", optional: true

  VERDICTS = %w[pass concerns fail].freeze

  validates :verdict, presence: true, inclusion: { in: VERDICTS }
end
