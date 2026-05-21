require "rails_helper"

# Phase 9.1 — turn-discipline end-to-end system spec.
#
# Exercises the three-trigger pipeline through a real browser (headless Chrome)
# with a stubbed Anthropic API and async ActionCable:
#
#   framing (on page load)  →  collecting (after pc_declaration)  →  resolution (after "go")
#
# Architecture note:
#   NarrationJob uses broadcast_replace_to targeting each narration event's dom_id. This
#   works for events present in the initial page HTML (framing: created synchronously
#   during ScenesController#play, so included in the first render). For resolution
#   narration events created AFTER the initial page load (inside pc_declarations#create),
#   broadcast_replace on a non-existent element is a no-op in Turbo.
#
#   Resolution narration therefore appears when the page is next rendered (reload or
#   subsequent visit). These specs use page reload after declaration(s) as the
#   synchronization/assertion mechanism.
#
# Queue adapter:
#   :inline  — NarrationJob runs synchronously inside the controller action, ensuring
#   the narration text is committed to the DB (and broadcast attempted) before the spec
#   proceeds. No perform_enqueued_jobs calls needed.
#
# Declaration LLM:
#   DeclarationLlm is stubbed to delegate to the regex-based DeclarationParser.
#   This avoids non-streaming Anthropic API calls for each player declaration,
#   while preserving realistic attribution behaviour (INCLUSIVE_GROUP_RE handles
#   "they hold" for companion check shortcuts, etc.).
RSpec.describe "Phase 9.1 turn discipline", type: :system, js: true do
  # Use inline adapter so NarrationJob runs synchronously inside the server
  # request thread. Eliminates job-queue timing races.
  around do |example|
    original = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = :inline
    example.run
  ensure
    ActiveJob::Base.queue_adapter = original
  end

  let(:password) { "correct horse battery staple" }
  let(:user)     { create(:user, password: password, password_confirmation: password) }

  before do
    # Switch ActionCable from the test adapter (queues in memory, never pushes to
    # WebSocket clients) to the async adapter (in-process pub/sub that delivers
    # to live WebSocket connections held by the Selenium browser).
    # Must happen before `visit` so the browser's WebSocket connects to async.
    require "action_cable/subscription_adapter/async"
    ActionCable.server.restart
    ActionCable.server.config.cable = { "adapter" => "async" }

    allow(Rails.application.credentials).to receive(:dig).with(:anthropic, :api_key).and_return("sk-test")
    Llm::Providers::Anthropic.reset_client!

    Capybara.app_host = "http://lvh.me"
    sign_in user
  end

  after do
    ActionCable.server.restart
    ActionCable.server.config.cable = { "adapter" => "test" }
    Capybara.app_host = "http://gygaxagain.com"
  end

  # ---------------------------------------------------------------------------
  # Scenario 1: Solo PC (no companion)
  # framing → declaration → resolution (no companion check needed)
  # ---------------------------------------------------------------------------
  describe "solo PC: framing → declare → resolve" do
    let!(:campaign) { create(:campaign, user:, name: "Dungeon Run") }
    let!(:aragorn)  do
      create(:player_character, campaign:, name: "Aragorn", role: "pc").tap do |pc|
        campaign.update!(main_character: pc)
      end
    end
    let!(:scene) { create(:scene, campaign:, title: "The Dark Passage") }

    before do
      # Stub DeclarationLlm to use the regex parser, bypassing the non-streaming
      # Anthropic tool-use API call. DeclarationParser handles "I step through
      # the arch." → Aragorn declaration via default-target attribution.
      allow(Narrator::DeclarationLlm).to receive(:call) do |text:, campaign:, focus_pc:, undeclared_pcs:, undeclared_companions:, **|
        Narrator::DeclarationParser.call(
          text: text, campaign: campaign, focus_pc: focus_pc,
          undeclared_pcs: undeclared_pcs, undeclared_companions: undeclared_companions
        )
      end
    end

    it "frames on load, then resolves after one declaration" do
      # With :inline adapter, NarrationJob runs synchronously inside ScenesController#play.
      # The framing narration is present in the initial page HTML (created before render).
      stub_anthropic_streaming(text_chunks: [ "You stand before a crumbling arch. ", "What does Aragorn do?" ])

      visit play_campaign_scene_path(campaign, scene)

      # Framing narration is in the initial HTML (inline job ran before page rendered).
      expect(page).to have_text("You stand before a crumbling arch.", wait: 5)
      expect(page).to have_text("What does Aragorn do?")

      # Phase is :idle (narration text ends with "?"), so state indicator doesn't render.
      expect(page).to have_no_css(".state-indicator", wait: 2)

      # Stub resolution narration. The job runs synchronously inside pc_declarations#create
      # via the :inline adapter.
      WebMock.reset!  # clear framing stub so resolution stub is unambiguous
      stub_anthropic_streaming(text_chunks: [ "Aragorn steps through the arch. ", "What does Aragorn do next?" ])

      # Player declares for Aragorn. No companion → advance_turn immediately enqueues
      # (and with :inline, runs) NarrationJob for resolution.
      #
      # Capture the highest existing narration id BEFORE the click so the helper
      # waits for the *new* resolution event. Without after_id, the helper could
      # return immediately on the previous (already-complete) framing narration
      # if the server hasn't yet created the resolution event when we query.
      narration_baseline_id = scene.events.where(kind: "narration").maximum(:id)
      fill_in "text", with: "I step through the arch."
      click_button "Send"

      # Synchronize on the DB row: don't reload until NarrationJob has finalized.
      # Without this, `visit` can race the POST and cancel the in-flight inline job.
      wait_for_latest_narration_complete!(scene: scene, after_id: narration_baseline_id)

      # Resolution narration was created and the job ran synchronously. The broadcast_replace
      # fires but the resolution element was not in the initial DOM, so the browser doesn't
      # update in real-time. Reload to render all events from the DB.
      visit play_campaign_scene_path(campaign, scene)

      # Resolution narration now appears in the fresh page render.
      expect(page).to have_text("Aragorn steps through the arch.", wait: 5)
      expect(page).to have_text("What does Aragorn do next?")

      # Verify the pc_declaration event also appears in the log.
      expect(page).to have_text("I step through the arch.")
    end
  end

  # ---------------------------------------------------------------------------
  # Scenario 2: PC + companion
  # framing → declare → companion-check prompt → "they hold" → resolve
  # ---------------------------------------------------------------------------
  describe "PC + companion: framing → declare → companion check → resolve" do
    let!(:campaign) { create(:campaign, user:, name: "Fellowship") }
    let!(:aragorn)  do
      create(:player_character, campaign:, name: "Aragorn", role: "pc").tap do |pc|
        campaign.update!(main_character: pc)
      end
    end
    let!(:caine)  { create(:player_character, campaign:, name: "Caine",   role: "companion") }
    let!(:scene)  { create(:scene, campaign:, title: "The Hidden Ford") }

    before do
      # Stub DeclarationLlm to use the regex parser for declaration attribution.
      # DeclarationParser handles:
      #   "I cross the river." → Aragorn declaration (default-target attribution)
      #   "they hold"          → Caine declaration via INCLUSIVE_GROUP_RE
      allow(Narrator::DeclarationLlm).to receive(:call) do |text:, campaign:, focus_pc:, undeclared_pcs:, undeclared_companions:, **|
        Narrator::DeclarationParser.call(
          text: text, campaign: campaign, focus_pc: focus_pc,
          undeclared_pcs: undeclared_pcs, undeclared_companions: undeclared_companions
        )
      end
    end

    it "frames, collects declaration, prompts companion check, then resolves on group shortcut" do
      stub_anthropic_streaming(text_chunks: [ "The river runs cold. ", "What does Aragorn do?" ])

      visit play_campaign_scene_path(campaign, scene)

      # Framing narration in initial HTML.
      expect(page).to have_text("The river runs cold.", wait: 5)
      expect(page).to have_text("What does Aragorn do?")

      # Player declares for Aragorn. With companion present, advance_turn creates a
      # companion_check gm_collection_prompt event — NOT a resolution narration.
      # No Anthropic call happens here; no stub needed for this step.
      fill_in "text", with: "I cross the river."
      click_button "Send"

      # Reload to see the gm_collection_prompt in the log.
      visit play_campaign_scene_path(campaign, scene)

      # The companion-check prompt is one of the three CollectionPrompt.companion_check templates:
      #   "Anything for Caine, or shall I run them?"
      #   "What about Caine?"
      #   "Anything from Caine?"
      expect(page).to have_text(/Anything (for|from) Caine|What about Caine/i, wait: 5)

      # Also verify the player's declaration is in the log.
      expect(page).to have_text("I cross the river.")

      # Stub resolution narration for the next step.
      WebMock.reset!
      stub_anthropic_streaming(text_chunks: [ "The party crosses the ford. ", "What does Aragorn do next?" ])

      # "they hold" matches INCLUSIVE_GROUP_RE in the regex DeclarationParser →
      # Caine declaration → advance_turn with companion_prompt_offered? true →
      # enqueue_resolution → NarrationJob runs inline in the POST's server thread.
      #
      # Capture the highest existing narration id BEFORE the click — see the
      # solo-PC scenario comment for the after_id rationale.
      narration_baseline_id = scene.events.where(kind: "narration").maximum(:id)
      fill_in "text", with: "they hold"
      click_button "Send"

      # Synchronize on the DB row before reloading. The helper waits for the
      # inline NarrationJob's finalize_success to commit, which removes the
      # second-reload-if-streaming hack that previously masked this race.
      wait_for_latest_narration_complete!(scene: scene, after_id: narration_baseline_id)

      # Reload to render the resolution narration from the DB.
      visit play_campaign_scene_path(campaign, scene)

      # Resolution narration now appears.
      expect(page).to have_text("The party crosses the ford.", wait: 5)
      expect(page).to have_text("What does Aragorn do next?")
    end
  end
end
