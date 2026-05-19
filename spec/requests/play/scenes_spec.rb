require "rails_helper"

RSpec.describe "Play::Scenes", type: :request do
  let(:user) { create(:user) }
  let(:other_user) { create(:user) }
  let(:campaign) { create(:campaign, user: user) }
  let(:scene) { create(:scene, campaign: campaign, title: "Tavern at Dusk") }

  describe "GET /campaigns/:campaign_id/scenes/:id/play" do
    context "unauthenticated" do
      it "redirects to sign-in" do
        get "/campaigns/#{campaign.id}/scenes/#{scene.id}/play"

        expect(response).to have_http_status(:found)
        expect(response.location).to include("/users/sign_in")
      end
    end

    context "authenticated" do
      before { sign_in user }

      it "renders the scene play page" do
        # Pre-create an event so we don't trigger framing on load
        create(:event, scene:, kind: "narration", payload: { "text" => "What do you do?" })

        get "/campaigns/#{campaign.id}/scenes/#{scene.id}/play"

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Tavern at Dusk")
      end

      it "404s for a scene in another user's campaign" do
        other_campaign = create(:campaign, user: other_user)
        other_scene    = create(:scene, campaign: other_campaign)

        get "/campaigns/#{other_campaign.id}/scenes/#{other_scene.id}/play"
        expect(response).to have_http_status(:not_found)
      end

      it "404s when the scene exists but does not belong to the campaign in the URL" do
        # Two campaigns under the same user; scene belongs to campaign A, URL uses campaign B.
        campaign_b = create(:campaign, user: user)

        get "/campaigns/#{campaign_b.id}/scenes/#{scene.id}/play"
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "framing trigger" do
    include ActiveJob::TestHelper

    it "enqueues a framing NarrationJob when scene has zero events" do
      user     = create(:user)
      campaign = create(:campaign, user:)
      create(:player_character, campaign:, name: "Aragorn", role: "pc").tap { campaign.update!(main_character: _1) }
      scene = create(:scene, campaign:)
      sign_in user
      expect {
        get play_campaign_scene_path(campaign, scene)
      }.to have_enqueued_job(NarrationJob).with(hash_including(trigger: "framing"))
    end

    it "does not enqueue framing when events exist" do
      user     = create(:user)
      campaign = create(:campaign, user:)
      create(:player_character, campaign:, name: "Aragorn", role: "pc").tap { campaign.update!(main_character: _1) }
      scene = create(:scene, campaign:)
      create(:event, scene:, kind: "narration", payload: { "text" => "What do you do?" })
      sign_in user
      expect {
        get play_campaign_scene_path(campaign, scene)
      }.not_to have_enqueued_job(NarrationJob)
    end
  end

  describe "GET /campaigns/:campaign_id/scenes/:id/play (revisit framing)" do
    let(:campaign)   { create(:campaign, user:) }
    let(:scene_a)    { create(:scene, campaign:, title: "Cemetery") }
    let(:scene_b)    { create(:scene, campaign:, title: "Entrance Hall") }

    before { sign_in user }

    it "fires revisit framing when the party just arrived back via a transition" do
      create(:event, scene: scene_a, kind: "narration", payload: { "text" => "you arrive" }, occurred_at: 1.minute.ago)
      create(:event, scene: scene_b, kind: "scene_transition",
             payload: { "from_scene_id" => scene_b.id, "to_scene_id" => scene_a.id },
             occurred_at: 30.seconds.ago)

      expect {
        get play_campaign_scene_path(campaign, scene_a)
      }.to have_enqueued_job(NarrationJob).with(hash_including(trigger: "revisit_framing"))
    end

    it "fires first-visit framing when scene has no events" do
      empty_scene = create(:scene, campaign:)
      expect {
        get play_campaign_scene_path(campaign, empty_scene)
      }.to have_enqueued_job(NarrationJob).with(hash_including(trigger: "framing"))
    end

    it "fires nothing on within-visit reload" do
      create(:event, scene: scene_a, kind: "narration",
             payload: { "text" => "you arrive" }, occurred_at: 1.minute.ago)
      # No transition event present anywhere — pure reload during visit.
      expect {
        get play_campaign_scene_path(campaign, scene_a)
      }.not_to have_enqueued_job(NarrationJob)
    end
  end

  describe "framing trigger — Turbo Drive 8 prefetch" do
    include ActiveJob::TestHelper

    let(:campaign) { create(:campaign, user:) }
    let(:scene)    { create(:scene, campaign:) }

    before do
      create(:player_character, campaign:, name: "Aragorn", role: "pc")
        .tap { campaign.update!(main_character: _1) }
      sign_in user
    end

    it "skips the framing side effect on a prefetch request" do
      # Modern Chrome/Edge: Sec-Purpose: prefetch
      expect {
        get play_campaign_scene_path(campaign, scene), headers: { "Sec-Purpose" => "prefetch" }
      }.not_to have_enqueued_job(NarrationJob)
      expect(scene.reload.events.count).to eq(0)
    end

    it "skips on Turbo-issued prefetch (X-Sec-Purpose header)" do
      expect {
        get play_campaign_scene_path(campaign, scene), headers: { "X-Sec-Purpose" => "prefetch" }
      }.not_to have_enqueued_job(NarrationJob)
    end

    it "fires framing on a follow-up real navigation after a prior prefetch" do
      # Simulates the real-world sequence: hover (prefetch) then click (real).
      get play_campaign_scene_path(campaign, scene), headers: { "Sec-Purpose" => "prefetch" }
      expect(scene.reload.events.count).to eq(0)

      expect {
        get play_campaign_scene_path(campaign, scene)
      }.to have_enqueued_job(NarrationJob).with(hash_including(trigger: "framing"))
    end
  end

  describe "framing trigger — stale streaming event recovery" do
    include ActiveJob::TestHelper

    let(:campaign) { create(:campaign, user:) }
    let(:scene)    { create(:scene, campaign:) }

    before do
      create(:player_character, campaign:, name: "Aragorn", role: "pc")
        .tap { campaign.update!(main_character: _1) }
      sign_in user
    end

    it "re-fires framing when the only event is a stale streaming framing (>30s old)" do
      stale = create(:event, scene:, kind: "narration",
                     payload: { "text" => "", "status" => "streaming", "trigger" => "framing" },
                     occurred_at: 2.minutes.ago)
      stale.update_column(:created_at, 2.minutes.ago)

      expect {
        get play_campaign_scene_path(campaign, scene)
      }.to have_enqueued_job(NarrationJob).with(hash_including(trigger: "framing"))

      expect { stale.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it "does NOT re-fire when the only event is a fresh streaming framing (<30s old)" do
      fresh = create(:event, scene:, kind: "narration",
                     payload: { "text" => "...", "status" => "streaming", "trigger" => "framing" },
                     occurred_at: 1.second.ago)

      expect {
        get play_campaign_scene_path(campaign, scene)
      }.not_to have_enqueued_job(NarrationJob)

      expect { fresh.reload }.not_to raise_error
    end

    it "does NOT re-fire when the only event is a completed framing" do
      complete = create(:event, scene:, kind: "narration",
                        payload: { "text" => "the scene is set", "status" => "complete", "trigger" => "framing" },
                        occurred_at: 2.minutes.ago)
      complete.update_column(:created_at, 2.minutes.ago)

      expect {
        get play_campaign_scene_path(campaign, scene)
      }.not_to have_enqueued_job(NarrationJob)

      expect { complete.reload }.not_to raise_error
    end

    it "does NOT touch a stale streaming framing if the scene also has other events" do
      stale = create(:event, scene:, kind: "narration",
                     payload: { "text" => "", "status" => "streaming", "trigger" => "framing" },
                     occurred_at: 2.minutes.ago)
      stale.update_column(:created_at, 2.minutes.ago)
      create(:event, scene:, kind: "narration",
             payload: { "text" => "later narration", "status" => "complete" },
             occurred_at: 1.minute.ago)

      expect {
        get play_campaign_scene_path(campaign, scene)
      }.not_to have_enqueued_job(NarrationJob)

      expect { stale.reload }.not_to raise_error
    end
  end
end
