require "rails_helper"

RSpec.describe "Play::Campaigns", type: :request do
  let(:user) { create(:user) }
  let(:other_user) { create(:user) }

  describe "GET /campaigns" do
    context "unauthenticated" do
      it "redirects to sign-in" do
        get "/campaigns"
        expect(response).to have_http_status(:found)
        expect(response.location).to include("/users/sign_in")
      end
    end

    context "authenticated" do
      before { sign_in user }

      it "renders the picker with the user's campaigns" do
        create(:campaign, user: user, name: "Mine")
        create(:campaign, user: other_user, name: "Theirs")

        get "/campaigns"
        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Mine")
        expect(response.body).not_to include("Theirs")
      end

      it "renders an Admin link in the apex nav chrome" do
        get "/campaigns"

        expect(response.body).to include("admin.gygaxagain.com/campaigns")
        expect(response.body).to match(%r{>\s*Admin\s*</a>})
      end
    end
  end

  describe "GET /campaigns/:id/play" do
    context "unauthenticated" do
      it "redirects to sign-in" do
        campaign = create(:campaign, user: user)
        get "/campaigns/#{campaign.id}/play"
        expect(response).to have_http_status(:found)
        expect(response.location).to include("/users/sign_in")
      end
    end

    context "authenticated" do
      before { sign_in user }

      context "with a most-recent scene_transition" do
        let(:campaign)   { create(:campaign, user:) }
        let!(:scene_a)   { create(:scene, campaign:, title: "Cemetery") }
        let!(:scene_b)   { create(:scene, campaign:, title: "Entrance Hall") }
        let!(:transition) {
          create(:event, scene: scene_a, kind: "scene_transition",
                 payload: { "from_scene_id" => scene_a.id, "to_scene_id" => scene_b.id })
        }

        it "redirects to the transition's to_scene" do
          get play_campaign_path(campaign)
          expect(response).to redirect_to(play_campaign_scene_path(campaign, scene_b))
        end
      end

      context "with no transitions but a start_scene set" do
        let(:campaign) { create(:campaign, user:) }
        let!(:start)   { create(:scene, campaign:, title: "Cemetery") }
        before { campaign.update!(start_scene: start) }

        it "redirects to the start scene" do
          get play_campaign_path(campaign)
          expect(response).to redirect_to(play_campaign_scene_path(campaign, start))
        end
      end

      context "with no transitions and no start_scene" do
        let(:campaign) { create(:campaign, user:) }

        it "renders an empty-state placeholder, not a picker" do
          get play_campaign_path(campaign)
          expect(response).to have_http_status(:ok)
          expect(response.body).not_to include("Choose a scene")
        end
      end

      it "renders the empty-state placeholder when the campaign has no scenes" do
        campaign = create(:campaign, user: user)

        get "/campaigns/#{campaign.id}/play"

        expect(response).to have_http_status(:ok)
        expect(response.body).to match(/no scenes yet/i)
      end

      it "updates last_played_campaign_id regardless of scene count" do
        campaign = create(:campaign, user: user)

        get "/campaigns/#{campaign.id}/play"

        expect(user.reload.last_played_campaign_id).to eq(campaign.id)
      end

      it "404s for another user's campaign" do
        other = create(:campaign, user: other_user)

        get "/campaigns/#{other.id}/play"
        expect(response).to have_http_status(:not_found)
      end
    end
  end
end
