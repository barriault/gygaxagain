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
#  fk_rails_...  (llm_call_id => llm_calls.id) ON DELETE => cascade
#  fk_rails_...  (scene_id => scenes.id) ON DELETE => cascade
#  fk_rails_...  (scene_transition_event_id => events.id) ON DELETE => nullify
#
require "rails_helper"

RSpec.describe SceneAudit do
  describe "validations" do
    it "is valid with a verdict and a scene" do
      audit = build(:scene_audit)
      expect(audit).to be_valid
    end

    it "requires a verdict" do
      audit = build(:scene_audit, verdict: nil)
      expect(audit).not_to be_valid
    end

    it "requires verdict to be one of pass/concerns/fail" do
      audit = build(:scene_audit, verdict: "nonsense")
      expect(audit).not_to be_valid
      expect(audit.errors[:verdict]).to be_present
    end

  end

  describe "per-visit scoping" do
    let(:scene) { create(:scene) }

    it "allows multiple audits per scene when each references a different transition event" do
      t1 = create(:event, :scene_transition, scene:,
                  payload: { "from_scene_id" => scene.id, "to_scene_id" => 999 })
      t2 = create(:event, :scene_transition, scene:,
                  payload: { "from_scene_id" => scene.id, "to_scene_id" => 999 })

      create(:scene_audit, scene:, scene_transition_event: t1)
      expect {
        create(:scene_audit, scene:, scene_transition_event: t2)
      }.not_to raise_error
    end

    it "rejects two audits sharing the same scene_transition_event" do
      t1 = create(:event, :scene_transition, scene:,
                  payload: { "from_scene_id" => scene.id, "to_scene_id" => 999 })

      create(:scene_audit, scene:, scene_transition_event: t1)
      expect {
        create(:scene_audit, scene:, scene_transition_event: t1)
      }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe "associations" do
    it "belongs to a scene" do
      audit = create(:scene_audit)
      expect(audit.scene).to be_a(Scene)
    end

    it "belongs to an llm_call" do
      audit = create(:scene_audit)
      expect(audit.llm_call).to be_a(LlmCall)
    end
  end

  describe "cascading delete from scene" do
    it "is removed when its scene is destroyed" do
      audit = create(:scene_audit)
      expect { audit.scene.destroy }.to change(SceneAudit, :count).by(-1)
    end
  end

  describe "llm_call destroy cascade" do
    let(:scene)    { create(:scene) }
    let(:llm_call) { create(:llm_call, scene:) }
    let(:transition_event) {
      create(:event, :scene_transition, scene:,
             payload: { "from_scene_id" => scene.id, "to_scene_id" => 999 })
    }

    it "destroys the audit when its llm_call is destroyed" do
      audit = create(:scene_audit, scene:, llm_call:, scene_transition_event: transition_event)
      expect { llm_call.destroy }.to change(SceneAudit, :count).by(-1)
      expect(SceneAudit.exists?(audit.id)).to be(false)
    end
  end
end
