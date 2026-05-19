require "rails_helper"

RSpec.describe Play::SceneTransitionService do
  include ActiveJob::TestHelper
  include TurboStreamsCaptureHelpers

  let(:campaign)        { create(:campaign) }
  let(:outgoing)        { create(:scene, campaign:, title: "Cemetery") }
  let(:incoming)        { create(:scene, campaign:, title: "Entrance Hall") }
  let(:narration_event) { create(:event, scene: outgoing, kind: "narration", payload: { "text" => "[[scene:entrance-hall]]" }) }

  describe ".perform" do
    it "creates a scene_transition event on the outgoing scene" do
      expect {
        described_class.perform(narration_event:, target_scene: incoming)
      }.to change { Event.where(kind: "scene_transition").count }.by(1)

      transition = Event.where(kind: "scene_transition").last
      expect(transition.scene).to eq(outgoing)
      expect(transition.payload["from_scene_id"]).to eq(outgoing.id)
      expect(transition.payload["to_scene_id"]).to eq(incoming.id)
      expect(transition.payload["reason"]).to eq("narrator_marker")
      expect(transition.payload["narration_event_id"]).to eq(narration_event.id)
    end

    it "enqueues a SceneAuditJob for the new transition event" do
      described_class.perform(narration_event:, target_scene: incoming)
      transition = Event.where(kind: "scene_transition").last
      expect(SceneAuditJob).to have_been_enqueued.with(scene_transition_event_id: transition.id)
    end

    it "broadcasts a turbo-stream redirect to the incoming scene URL" do
      install_turbo_capture!
      described_class.perform(narration_event:, target_scene: incoming)

      visits = captured_turbo_broadcasts
        .select { |b| b[:method] == :broadcast_action_to }
        .select { |b| b[:kwargs][:action] == :visit }
      expect(visits.size).to eq(1)
      expect(visits.first[:kwargs][:target] || visits.first[:kwargs][:url]).to include("/campaigns/#{campaign.id}/scenes/#{incoming.id}/play")
    end
  end
end
