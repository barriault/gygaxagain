require "rails_helper"

RSpec.describe "Scene transition flow", type: :request do
  include ActiveJob::TestHelper

  let(:user)     { create(:user) }
  let(:campaign) { create(:campaign, user:) }
  let!(:cemetery) { create(:scene, campaign:, title: "Cemetery & Tomb Approach", position: 1) }
  let!(:entrance) { create(:scene, campaign:, title: "Entrance Hall",            position: 2) }
  let!(:office)   { create(:scene, campaign:, title: "Office of Records",        position: 3) }
  let!(:main_pc) do
    create(:player_character, campaign:, name: "Aragorn", role: "pc").tap do |pc|
      campaign.update!(main_character: pc, start_scene: cemetery)
    end
  end

  # Each PC declaration POST hits Narrator::DeclarationLlm (a non-streaming
  # tool-call). We're testing the scene-transition flow, not declaration
  # parsing, so stub it to attribute the text to the main PC verbatim.
  before do
    sign_in user
    Llm::Providers::Anthropic.reset_client!
    allow(Narrator::DeclarationLlm).to receive(:call) do |text:, **|
      Narrator::DeclarationParser::Success.new(declarations: [ { pc: main_pc, text: text } ])
    end
  end

  it "transitions cemetery -> entrance -> office -> back to cemetery" do
    # 1) Campaign auto-resumes to start scene.
    get play_campaign_path(campaign)
    expect(response).to redirect_to(play_campaign_scene_path(campaign, cemetery))

    # 2) Visit cemetery; first-visit framing fires.
    stub_anthropic_streaming(text_chunks: [ "You arrive at the cemetery. What does Aragorn do?" ])
    perform_enqueued_jobs do
      get play_campaign_scene_path(campaign, cemetery)
    end
    expect(cemetery.events.where(kind: "narration").count).to eq(1)

    # 3) Player declares movement; narrator emits a marker.
    post campaign_scene_pc_declarations_path(campaign, cemetery),
         params: { text: "I head into the tomb's entrance hall." }
    stub_anthropic_streaming(
      text_chunks: [ "You turn and step toward the entrance hall.\n\n", "[[scene:entrance-hall" ],
      stop_reason: "stop_sequence",
      stop_sequence: "]]"
    )
    # Run only NarrationJob so the SceneAuditJob it enqueues stays in the
    # queue and can be asserted with `have_been_enqueued`.
    perform_enqueued_jobs(only: NarrationJob)

    expect(Event.where(kind: "scene_transition").count).to eq(1)
    transition_1 = Event.where(kind: "scene_transition").last
    expect(transition_1.scene).to eq(cemetery)
    expect(transition_1.payload["to_scene_id"]).to eq(entrance.id)

    expect(SceneAuditJob).to have_been_enqueued.with(scene_transition_event_id: transition_1.id)

    # 4) Player visits entrance; first-visit framing fires there.
    stub_anthropic_streaming(text_chunks: [ "The hall is lined with sarcophagi. What does Aragorn do?" ])
    perform_enqueued_jobs(only: NarrationJob) do
      get play_campaign_scene_path(campaign, entrance)
    end
    expect(entrance.events.where(kind: "narration").count).to eq(1)

    # 5) Move to office.
    post campaign_scene_pc_declarations_path(campaign, entrance),
         params: { text: "I peek into the office of records." }
    stub_anthropic_streaming(
      text_chunks: [ "You slip through the side door.\n\n", "[[scene:office-of-records" ],
      stop_reason: "stop_sequence",
      stop_sequence: "]]"
    )
    perform_enqueued_jobs(only: NarrationJob)
    expect(Event.where(kind: "scene_transition").count).to eq(2)

    # 6) Visit office; framing fires.
    stub_anthropic_streaming(text_chunks: [ "Nothing of interest in the office. What does Aragorn do?" ])
    perform_enqueued_jobs(only: NarrationJob) do
      get play_campaign_scene_path(campaign, office)
    end

    # 7) Move back to cemetery.
    post campaign_scene_pc_declarations_path(campaign, office),
         params: { text: "I head back to the cemetery." }
    stub_anthropic_streaming(
      text_chunks: [ "You retrace your steps.\n\n", "[[scene:cemetery-tomb-approach" ],
      stop_reason: "stop_sequence",
      stop_sequence: "]]"
    )
    perform_enqueued_jobs(only: NarrationJob)

    expect(Event.where(kind: "scene_transition").count).to eq(3)

    # 8) Visiting cemetery again fires REVISIT framing, not first-visit.
    expect {
      get play_campaign_scene_path(campaign, cemetery)
    }.to have_enqueued_job(NarrationJob).with(hash_including(trigger: "revisit_framing"))
  end
end
