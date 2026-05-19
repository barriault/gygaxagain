require "rails_helper"

RSpec.describe "Admin::Campaigns", type: :request do
  before { host! "admin.gygaxagain.com" }

  let(:user) { create(:user) }
  let(:other_user) { create(:user) }

  describe "GET /campaigns" do
    context "unauthenticated" do
      it "redirects to apex sign-in" do
        get "/campaigns"
        expect(response).to have_http_status(:found)
        expect(response.location).to include("gygaxagain.com/users/sign_in")
      end
    end

    context "authenticated" do
      before { sign_in user }

      it "renders the index with the user's campaigns" do
        create(:campaign, user: user, name: "Mine")
        create(:campaign, user: other_user, name: "Theirs")

        get "/campaigns"
        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Mine")
        expect(response.body).not_to include("Theirs")
      end

      it "renders an empty-state when the user has no campaigns" do
        get "/campaigns"
        expect(response).to have_http_status(:ok)
        expect(response.body).to match(/no campaigns/i)
      end
    end
  end

  describe "GET /campaigns/:id" do
    let(:campaign) { create(:campaign, user: user, name: "Curse of Strahd") }
    let(:other_user) { create(:user) }
    let(:other_campaign) { create(:campaign, user: other_user) }

    context "authenticated" do
      before { sign_in user }

      it "renders the show page for the user's campaign" do
        get "/campaigns/#{campaign.id}"

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Curse of Strahd")
      end

      it "404s for another user's campaign" do
        get "/campaigns/#{other_campaign.id}"

        expect(response).to have_http_status(:not_found)
      end
    end

    context "unauthenticated" do
      it "redirects to apex sign-in" do
        get "/campaigns/#{campaign.id}"

        expect(response).to have_http_status(:found)
        expect(response.location).to include("gygaxagain.com/users/sign_in")
      end
    end
  end

  describe "GET /campaigns/new" do
    context "unauthenticated" do
      it "redirects to apex sign-in" do
        get "/campaigns/new"
        expect(response).to have_http_status(:found)
        expect(response.location).to include("gygaxagain.com/users/sign_in")
      end
    end

    context "authenticated" do
      before { sign_in user }

      it "renders the form" do
        get "/campaigns/new"
        expect(response).to have_http_status(:ok)
        expect(response.body).to match(/New campaign/i)
        expect(response.body).to include('action="/campaigns"')
      end
    end
  end

  describe "POST /campaigns" do
    context "unauthenticated" do
      it "redirects to apex sign-in" do
        post "/campaigns", params: { campaign: { name: "X" } }
        expect(response).to have_http_status(:found)
        expect(response.location).to include("gygaxagain.com/users/sign_in")
      end
    end

    context "authenticated" do
      before { sign_in user }

      it "creates a campaign owned by the current user and redirects to the index" do
        expect {
          post "/campaigns", params: { campaign: { name: "Strahd", description: "Ravenloft" } }
        }.to change { user.campaigns.count }.by(1)

        expect(response).to have_http_status(:found)
        expect(response.location).to include("/campaigns")

        created = Campaign.find_by!(name: "Strahd")
        expect(created.user_id).to eq(user.id)
        expect(created.description).to eq("Ravenloft")
      end

      it "renders the flash notice with Stimulus dismissal wiring on the followed redirect" do
        post "/campaigns", params: { campaign: { name: "Strahd" } }
        follow_redirect!

        expect(response.body).to include("Campaign created.")
        expect(response.body).to include('data-controller="flash"')
        expect(response.body).to include('data-action="click->flash#dismiss"')
      end

      it "rerenders the form with 422 on invalid input" do
        post "/campaigns", params: { campaign: { name: "" } }
        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.body).to match(/can.?t be blank|prohibited this/i)
      end
    end
  end

  describe "GET /campaigns/:id/edit" do
    context "unauthenticated" do
      it "redirects to apex sign-in" do
        campaign = create(:campaign, user: user)
        get "/campaigns/#{campaign.id}/edit"
        expect(response).to have_http_status(:found)
        expect(response.location).to include("gygaxagain.com/users/sign_in")
      end
    end

    context "authenticated as owner" do
      before { sign_in user }

      it "renders the edit form" do
        campaign = create(:campaign, user: user, name: "Strahd")
        get "/campaigns/#{campaign.id}/edit"
        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Strahd")
      end
    end

    context "authenticated as another user" do
      before { sign_in other_user }

      it "404s on the foreign campaign" do
        foreign = create(:campaign, user: user)
        get "/campaigns/#{foreign.id}/edit"
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "PATCH /campaigns/:id" do
    context "authenticated as owner" do
      before { sign_in user }

      it "updates the campaign and redirects to the index" do
        campaign = create(:campaign, user: user, name: "Old")
        patch "/campaigns/#{campaign.id}", params: { campaign: { name: "New" } }

        expect(response).to have_http_status(:found)
        expect(response.location).to include("/campaigns")
        expect(campaign.reload.name).to eq("New")
      end

      it "rerenders the form with 422 on invalid input" do
        campaign = create(:campaign, user: user, name: "Keep")
        patch "/campaigns/#{campaign.id}", params: { campaign: { name: "" } }
        expect(response).to have_http_status(:unprocessable_entity)
        expect(campaign.reload.name).to eq("Keep")
      end
    end

    context "authenticated as another user" do
      before { sign_in other_user }

      it "404s on the foreign campaign and does not mutate it" do
        foreign = create(:campaign, user: user, name: "Theirs")
        patch "/campaigns/#{foreign.id}", params: { campaign: { name: "Hijacked" } }
        expect(response).to have_http_status(:not_found)
        expect(foreign.reload.name).to eq("Theirs")
      end
    end
  end

  describe "DELETE /campaigns/:id" do
    context "unauthenticated" do
      it "redirects to apex sign-in" do
        campaign = create(:campaign, user: user)
        delete "/campaigns/#{campaign.id}"
        expect(response).to have_http_status(:found)
        expect(response.location).to include("gygaxagain.com/users/sign_in")
      end
    end

    context "authenticated as owner" do
      before { sign_in user }

      it "deletes the campaign and redirects to the index" do
        campaign = create(:campaign, user: user)
        expect { delete "/campaigns/#{campaign.id}" }
          .to change { user.campaigns.count }.by(-1)
        expect(response).to have_http_status(:found)
        expect(response.location).to include("/campaigns")
      end

      it "nullifies last_played_campaign_id when deleting the last-played campaign" do
        campaign = create(:campaign, user: user)
        user.update_column(:last_played_campaign_id, campaign.id)

        delete "/campaigns/#{campaign.id}"

        user.reload
        expect(user.last_played_campaign_id).to be_nil
      end
    end

    context "authenticated as another user" do
      before { sign_in other_user }

      it "404s on the foreign campaign and does not delete it" do
        foreign = create(:campaign, user: user)
        expect { delete "/campaigns/#{foreign.id}" }
          .not_to change(Campaign, :count)
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "main_character_id" do
    let(:user) { create(:user) }
    before { sign_in user; host! "admin.gygaxagain.com" }

    it "assigns the main character on update" do
      campaign = create(:campaign, user:)
      aragorn  = create(:player_character, campaign:, name: "Aragorn")
      patch admin_campaign_path(campaign), params: { campaign: { main_character_id: aragorn.id } }
      expect(campaign.reload.main_character).to eq(aragorn)
    end

    it "accepts nil (unsetting)" do
      campaign = create(:campaign, user:)
      aragorn  = create(:player_character, campaign:, name: "Aragorn")
      campaign.update!(main_character: aragorn)
      patch admin_campaign_path(campaign), params: { campaign: { main_character_id: "" } }
      expect(campaign.reload.main_character).to be_nil
    end
  end

  describe "PATCH /campaigns/:id with start_scene_id" do
    let(:user) { create(:user) }
    before { sign_in user; host! "admin.gygaxagain.com" }

    let(:campaign) { create(:campaign, user:) }
    let!(:scene)   { create(:scene, campaign:) }

    it "persists start_scene_id" do
      patch admin_campaign_path(campaign), params: { campaign: { start_scene_id: scene.id } }
      expect(campaign.reload.start_scene).to eq(scene)
    end
  end
end
