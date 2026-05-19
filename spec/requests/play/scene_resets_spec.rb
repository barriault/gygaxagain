require "rails_helper"

RSpec.describe "Play::SceneResets", type: :request do
  let(:user)     { create(:user) }
  let(:campaign) { create(:campaign, user:) }
  let(:scene)    { create(:scene, campaign:) }
  let(:other)    { create(:scene, campaign:) }

  before { sign_in user }

  context "on a revisit (prior arrival exists)" do
    let!(:visit1_narration) {
      create(:event, scene:, kind: "narration",
             payload: { "text" => "visit 1 narration", "status" => "complete" },
             occurred_at: 5.minutes.ago)
    }
    let!(:outbound) {
      create(:event, scene:, kind: "scene_transition",
             payload: { "from_scene_id" => scene.id, "to_scene_id" => other.id },
             occurred_at: 4.minutes.ago)
    }
    let!(:return_transition) {
      create(:event, scene: other, kind: "scene_transition",
             payload: { "from_scene_id" => other.id, "to_scene_id" => scene.id },
             occurred_at: 2.minutes.ago)
    }
    let!(:visit2_narration) {
      create(:event, scene:, kind: "narration",
             payload: { "text" => "visit 2 narration", "status" => "complete" },
             occurred_at: 1.minute.ago)
    }

    it "clears only current-visit events; prior-visit events stay" do
      post campaign_scene_reset_path(campaign, scene)

      expect { visit1_narration.reload }.not_to raise_error
      expect { outbound.reload         }.not_to raise_error
      expect { return_transition.reload }.not_to raise_error
      expect { visit2_narration.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it "clears only LLM calls created after the visit started" do
      old_call = create(:llm_call, scene:, created_at: 10.minutes.ago)
      new_call = create(:llm_call, scene:, created_at: 30.seconds.ago)
      post campaign_scene_reset_path(campaign, scene)
      expect { old_call.reload }.not_to raise_error
      expect { new_call.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  context "on a first visit (no prior arrivals)" do
    let!(:event) {
      create(:event, scene:, kind: "narration",
             payload: { "text" => "first visit", "status" => "complete" })
    }

    it "clears everything (current visit IS the whole scene)" do
      post campaign_scene_reset_path(campaign, scene)
      expect { event.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end
end
