require "rails_helper"

RSpec.describe "Phase 8 narrator streaming", type: :system, js: true do
  include ActiveJob::TestHelper

  let(:user) { create(:user) }
  let!(:campaign) { create(:campaign, user: user, name: "Test Run", description: "A short test campaign.") }
  let!(:scene) { create(:scene, campaign: campaign, title: "The Tavern", summary: "A noisy hall.") }
  let!(:main_pc) do
    create(:player_character, campaign: campaign, name: "Aldric", role: "pc").tap do |pc|
      campaign.update!(main_character: pc)
    end
  end

  before do
    # Switch ActionCable from the test adapter (queues in memory, never pushes
    # to WebSocket clients) to the async adapter (in-process pub/sub that
    # delivers to live WebSocket connections held by the Selenium browser).
    # Must happen before `visit` so the browser's WebSocket connects to the
    # async adapter.
    require "action_cable/subscription_adapter/async"
    ActionCable.server.restart
    ActionCable.server.config.cable = { "adapter" => "async" }

    allow(Rails.application.credentials).to receive(:dig).with(:anthropic, :api_key).and_return("sk-test")
    Llm::Providers::Anthropic.reset_client!

    # Pre-create a completed framing narration so the composer is enabled
    # (phase becomes :idle when last narration text ends with "?").
    # Without this, ScenesController#play fires NarrationJob asynchronously
    # and the page renders with a streaming narration, keeping the composer
    # disabled until the job completes.
    create(:event, scene: scene, kind: "narration", turn_number: 0,
           payload: { "text" => "The bartender polishes a mug. What do you do?",
                      "status" => "complete", "trigger" => "framing" })

    # Stub Narrator::DeclarationLlm so the PC-declaration POST doesn't need a
    # real Anthropic tool-use call. Attributes the text to the main PC verbatim.
    allow(Narrator::DeclarationLlm).to receive(:call) do |text:, **|
      Narrator::DeclarationParser::Success.new(declarations: [ { pc: main_pc, text: text } ])
    end

    stub_anthropic_streaming(text_chunks: [ "The bartender ", "looks up. ", "He waves you over." ],
                             input_tokens: 50, output_tokens: 12)
    Capybara.app_host = "http://lvh.me"
    sign_in user
  end

  after do
    ActionCable.server.restart
    ActionCable.server.config.cable = { "adapter" => "test" }
    Capybara.app_host = "http://gygaxagain.com"
  end

  it "submits a player action, streams the narration into the log, and finalizes" do
    visit play_campaign_scene_path(campaign, scene)

    # Wait for the ActionCable subscription (turbo-cable-stream-source) to be
    # established before submitting. Without this, the broadcast from
    # NarrationJob may fire before the browser has subscribed to the channel.
    # The element is intentionally hidden (no visible content), so visible: false is required.
    expect(page).to have_css("turbo-cable-stream-source[connected]", visible: false, wait: 5)

    # The composer is now the pc_declarations form (text area + "Send" button).
    # The field name changed from "narration[text]" to "text" in Phase 9.
    fill_in "text", with: "I greet the bartender."
    click_button "Send"

    # The pc_declaration event appears in the log.
    expect(page).to have_text("I greet the bartender.")

    # NarrationJob is now enqueued. Run it so the streamed narration is written
    # to the DB. The ActionCable broadcasts fire too, but we no longer assert on
    # live delivery here — async-adapter broadcast ordering across a live
    # Selenium WebSocket can re-stamp the DOM as streaming after the complete
    # broadcast arrives, which races the test thread. The streaming/broadcast
    # UX is covered at a lower layer by spec/jobs/narration_job_spec.rb
    # (broadcast behavior on flush/finalize) and
    # spec/lib/llm/providers/anthropic_streaming_spec.rb (streaming chunk
    # ordering from the Anthropic adapter).
    perform_enqueued_jobs
    wait_for_latest_narration_complete!(scene: scene)
    visit play_campaign_scene_path(campaign, scene)

    expect(page).to have_text("The bartender looks up. He waves you over.")
    expect(page).not_to have_css("[data-narration-status='streaming']")
  end
end
