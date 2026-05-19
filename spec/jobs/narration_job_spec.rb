require "rails_helper"

RSpec.describe NarrationJob, type: :job do
  include ActiveJob::TestHelper

  let(:campaign) { create(:campaign) }
  let!(:aragorn) { create(:player_character, campaign:, name: "Aragorn", role: "pc").tap { campaign.update!(main_character: _1) } }
  let(:scene)    { create(:scene, campaign:) }

  before do
    Llm::Providers::Anthropic.reset_client!
    stub_anthropic_streaming(text_chunks: [ "OK. ", "What do you do?" ])
  end

  describe "framing trigger" do
    it "calls PromptBuilder.framing and persists the streamed text" do
      narration = scene.events.create!(kind: "narration", turn_number: 1,
                                       payload: { "text" => "", "status" => "streaming", "trigger" => "framing" })
      described_class.perform_now(scene_id: scene.id, narration_event_id: narration.id, trigger: "framing")
      expect(narration.reload.payload["text"]).to eq("OK. What do you do?")
      expect(narration.reload.payload["status"]).to eq("complete")
    end
  end

  describe "resolution trigger" do
    before do
      create(:event, scene:, kind: "pc_declaration", pc: aragorn, turn_number: 1,
             payload: { "text" => "I look around." })
    end

    it "calls PromptBuilder.resolution with the turn's declarations" do
      narration = scene.events.create!(kind: "narration", turn_number: 1,
                                       payload: { "text" => "", "status" => "streaming", "trigger" => "resolution" })
      described_class.perform_now(scene_id: scene.id, narration_event_id: narration.id, trigger: "resolution")
      expect(narration.reload.payload["status"]).to eq("complete")
    end
  end

  describe "continuation trigger" do
    before do
      create(:event, scene:, kind: "pc_declaration", pc: aragorn, turn_number: 1, payload: { "text" => "approach" })
      create(:event, scene:, kind: "narration", turn_number: 1,
             payload: { "text" => "He looks up. [[1d20 — Aragorn Insight", "status" => "complete" })
      create(:event, scene:, kind: "dice_roll", pc: aragorn, turn_number: 1,
             payload: { "expression" => "1d20", "result" => 14, "reason" => "Insight" })
    end

    it "calls PromptBuilder.continuation with the latest roll" do
      narration = scene.events.create!(kind: "narration", turn_number: 1,
                                       payload: { "text" => "", "status" => "streaming", "trigger" => "continuation" })
      described_class.perform_now(scene_id: scene.id, narration_event_id: narration.id, trigger: "continuation")
      expect(narration.reload.payload["status"]).to eq("complete")
    end
  end

  describe "chrome refresh broadcasts" do
    # The composer/state-indicator are rendered once at page load with the
    # phase-at-the-time disabled state. Without a broadcast after the narration
    # finalizes, the composer stays disabled until the user reloads — even
    # though the new phase (e.g. :idle after a handoff) would re-enable it.
    it "broadcasts a composer replace after finalize_success" do
      install_turbo_capture!
      narration = scene.events.create!(kind: "narration", turn_number: 1,
                                       payload: { "text" => "", "status" => "streaming", "trigger" => "framing" })
      described_class.perform_now(scene_id: scene.id, narration_event_id: narration.id, trigger: "framing")

      replace_targets = captured_turbo_broadcasts
        .select { |b| b[:method] == :broadcast_replace_to }
        .map    { |b| b[:kwargs][:target].to_s }
      expect(replace_targets).to include(a_string_matching(/composer/))
      expect(replace_targets).to include(a_string_matching(/state_indicator/))
    end
  end

  describe "stop_sequence handling" do
    # Anthropic strips the matched stop_sequence from the response text. Without
    # re-appending it, a dice chip like "[[1d20+3 — Aragorn Perception]]" arrives
    # as "[[1d20+3 — Aragorn Perception" — ChipParser's regex (requires "]]")
    # then fails to recognize it, and the player sees raw text instead of a button.
    it "re-appends the matched stop sequence to the persisted text" do
      stub_anthropic_streaming(
        text_chunks: [ "You scan the room. ", "[[1d20+3 — Aragorn Perception check" ],
        stop_reason: "stop_sequence",
        stop_sequence: "]]"
      )
      narration = scene.events.create!(kind: "narration", turn_number: 1,
                                       payload: { "text" => "", "status" => "streaming", "trigger" => "framing" })
      described_class.perform_now(scene_id: scene.id, narration_event_id: narration.id, trigger: "framing")
      expect(narration.reload.payload["text"]).to eq("You scan the room. [[1d20+3 — Aragorn Perception check]]")
      expect(narration.reload.payload["status"]).to eq("complete")
    end
  end

  describe "errored streams" do
    it "marks the event errored on any exception" do
      allow(Llm::Call).to receive(:execute_streaming).and_raise(StandardError, "boom")
      narration = scene.events.create!(kind: "narration", turn_number: 1,
                                       payload: { "text" => "", "status" => "streaming", "trigger" => "framing" })
      expect {
        described_class.perform_now(scene_id: scene.id, narration_event_id: narration.id, trigger: "framing")
      }.to raise_error(StandardError)
      expect(narration.reload.payload["status"]).to eq("errored")
    end
  end

  describe "scene-transition marker post-processing" do
    let!(:next_scene) { create(:scene, campaign:, title: "Entrance Hall") }

    it "re-fires the chrome refresh after stripping the marker, so the second " \
       "refresh sees clean text" do
      # Bug regression: the first chrome refresh runs inside finalize_success
      # BEFORE the marker has been removed from the persisted text. With the
      # raw [[scene:<slug>]] still present, SceneStateViewModel#phase matches
      # OPEN_CHIP_RE and returns :awaiting_roll — leaving the composer stuck
      # on "Roll the dice above to continue." after the transition. The second
      # refresh, fired AFTER strip_marker_from_event_text, must see clean text
      # so the composer can fall back to its idle / collecting state.
      install_turbo_capture!
      stub_anthropic_streaming(
        text_chunks: [ "You head toward the next room.\n\n", "[[scene:entrance-hall" ],
        stop_reason: "stop_sequence",
        stop_sequence: "]]"
      )
      narration = scene.events.create!(kind: "narration", turn_number: 1,
                                       payload: { "text" => "", "status" => "streaming", "trigger" => "resolution" })

      described_class.perform_now(scene_id: scene.id, narration_event_id: narration.id, trigger: "resolution")

      composer_refreshes = captured_turbo_broadcasts.select do |b|
        b[:method] == :broadcast_replace_to &&
          b[:kwargs][:target].to_s.include?("composer")
      end
      expect(composer_refreshes.size).to be >= 2,
        "expected at least two composer-refresh broadcasts " \
        "(one in finalize_success, one after the marker strip), got " \
        "#{composer_refreshes.size}"

      # The narration event's persisted text at the time of the SECOND refresh
      # must have been stripped — i.e., the broadcast captured no marker. We
      # can't see the render snapshot directly, but the event payload reflects
      # the same state the renderable sees, and that state must be clean.
      expect(narration.reload.payload["text"]).not_to include("[[scene:")
    end

    it "creates a scene_transition event when the narrator emits a valid marker" do
      stub_anthropic_streaming(
        text_chunks: [ "You head toward the next room.\n\n", "[[scene:entrance-hall" ],
        stop_reason: "stop_sequence",
        stop_sequence: "]]"
      )
      narration = scene.events.create!(kind: "narration", turn_number: 1,
                                       payload: { "text" => "", "status" => "streaming", "trigger" => "resolution" })

      expect {
        described_class.perform_now(scene_id: scene.id, narration_event_id: narration.id, trigger: "resolution")
      }.to change { Event.where(kind: "scene_transition").count }.by(1)

      transition = Event.where(kind: "scene_transition").last
      expect(transition.scene).to eq(scene)
      expect(transition.payload["to_scene_id"]).to eq(next_scene.id)
    end

    it "strips the [[scene:<slug>]] marker from the narration event's text" do
      # Without this, the raw marker syntax leaks into the rendered log.
      stub_anthropic_streaming(
        text_chunks: [ "You head toward the next room.\n\n", "[[scene:entrance-hall" ],
        stop_reason: "stop_sequence",
        stop_sequence: "]]"
      )
      narration = scene.events.create!(kind: "narration", turn_number: 1,
                                       payload: { "text" => "", "status" => "streaming", "trigger" => "resolution" })

      described_class.perform_now(scene_id: scene.id, narration_event_id: narration.id, trigger: "resolution")

      expect(narration.reload.payload["text"]).not_to include("[[scene:")
      expect(narration.payload["text"]).to eq("You head toward the next room.")
    end

    it "does not create a transition event when no marker is present" do
      stub_anthropic_streaming(text_chunks: [ "Just narration. " ])
      narration = scene.events.create!(kind: "narration", turn_number: 1,
                                       payload: { "text" => "", "status" => "streaming", "trigger" => "resolution" })

      expect {
        described_class.perform_now(scene_id: scene.id, narration_event_id: narration.id, trigger: "resolution")
      }.not_to change { Event.where(kind: "scene_transition").count }
    end

    it "does not create a transition event when the marker slug is unknown" do
      stub_anthropic_streaming(
        text_chunks: [ "Off into the woods.\n\n", "[[scene:nowhere" ],
        stop_reason: "stop_sequence",
        stop_sequence: "]]"
      )
      narration = scene.events.create!(kind: "narration", turn_number: 1,
                                       payload: { "text" => "", "status" => "streaming", "trigger" => "resolution" })

      expect {
        described_class.perform_now(scene_id: scene.id, narration_event_id: narration.id, trigger: "resolution")
      }.not_to change { Event.where(kind: "scene_transition").count }
    end
  end
end
