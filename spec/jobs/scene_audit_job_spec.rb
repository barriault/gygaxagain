require "rails_helper"

RSpec.describe SceneAuditJob, type: :job do
  let(:campaign)   { create(:campaign) }
  let(:scene)      { create(:scene, campaign:, title: "Cemetery") }
  let(:next_scene) { create(:scene, campaign:, title: "Entrance Hall") }
  let!(:narration) { create(:event, scene:, kind: "narration", payload: { "text" => "depart" }) }
  let!(:transition) {
    create(:event, scene:, kind: "scene_transition",
           payload: { "from_scene_id" => scene.id, "to_scene_id" => next_scene.id })
  }

  before do
    allow(Rails.application.credentials).to receive(:dig).with(:anthropic, :api_key).and_return("sk-test")
    Llm::Providers::Anthropic.reset_client!

    stub_request(:post, "https://api.anthropic.com/v1/messages").to_return(
      status: 200,
      headers: { "Content-Type" => "application/json" },
      body: {
        id: "msg_audit_1", type: "message", role: "assistant", model: "claude-sonnet-4-6",
        content: [ { type: "text", text: '{"verdict":"pass","summary":"All good"}' } ],
        stop_reason: "end_turn", stop_sequence: nil,
        usage: { input_tokens: 100, output_tokens: 200,
                 cache_creation_input_tokens: 0, cache_read_input_tokens: 0 }
      }.to_json
    )
  end

  it "creates one SceneAudit per visit (linked to the transition event)" do
    expect {
      described_class.perform_now(scene_transition_event_id: transition.id)
    }.to change(SceneAudit, :count).by(1)

    audit = SceneAudit.last
    expect(audit.scene).to eq(scene)
    expect(audit.scene_transition_event).to eq(transition)
    expect(audit.verdict).to eq("pass")
  end

  it "is idempotent - a second call with the same transition is a no-op" do
    described_class.perform_now(scene_transition_event_id: transition.id)
    expect {
      described_class.perform_now(scene_transition_event_id: transition.id)
    }.not_to change(SceneAudit, :count)
  end
end
