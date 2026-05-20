require "rails_helper"

RSpec.describe "Admin::Factions", type: :request do
  before { host! "admin.gygaxagain.com" }

  let(:user) { create(:user) }
  let(:other_user) { create(:user) }
  let(:campaign) { create(:campaign, user: user) }

  describe "GET /campaigns/:campaign_id/factions/new" do
    context "authenticated" do
      before { sign_in user }

      it "renders the new-faction form" do
        get "/campaigns/#{campaign.id}/factions/new"

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("New faction")
      end
    end

    context "unauthenticated" do
      it "redirects to apex sign-in" do
        get "/campaigns/#{campaign.id}/factions/new"
        expect(response).to have_http_status(:found)
        expect(response.location).to include("gygaxagain.com/users/sign_in")
      end
    end
  end

  describe "POST /campaigns/:campaign_id/factions" do
    before { sign_in user }

    it "creates the faction and redirects to its show page" do
      expect {
        post "/campaigns/#{campaign.id}/factions",
             params: { faction: { name: "Crimson Hand", public_description: "Dockyard cabal." } }
      }.to change { campaign.factions.count }.by(1)

      faction = campaign.factions.last
      expect(response).to redirect_to("/campaigns/#{campaign.id}/factions/#{faction.id}")
    end

    it "re-renders the form on validation failure" do
      post "/campaigns/#{campaign.id}/factions",
           params: { faction: { name: "", public_description: "" } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("can&#39;t be blank").or include("can't be blank")
    end
  end

  describe "GET /campaigns/:campaign_id/factions/:id" do
    let!(:faction) { create(:faction, campaign: campaign, name: "Crimson Hand") }

    before { sign_in user }

    it "renders the faction show page with secrets section" do
      get "/campaigns/#{campaign.id}/factions/#{faction.id}"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Crimson Hand")
      expect(response.body).to include("No secrets yet")
    end
  end

  describe "GET /campaigns/:campaign_id/factions/:id/edit" do
    let!(:faction) { create(:faction, campaign: campaign, name: "Existing") }

    before { sign_in user }

    it "renders the edit form prefilled" do
      get "/campaigns/#{campaign.id}/factions/#{faction.id}/edit"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Edit faction")
      expect(response.body).to include("Existing")
    end
  end

  describe "PATCH /campaigns/:campaign_id/factions/:id" do
    let!(:faction) { create(:faction, campaign: campaign, name: "Old") }

    before { sign_in user }

    it "updates the faction and redirects to its show page" do
      patch "/campaigns/#{campaign.id}/factions/#{faction.id}",
            params: { faction: { name: "New", public_description: "Updated" } }

      expect(response).to redirect_to("/campaigns/#{campaign.id}/factions/#{faction.id}")
      expect(faction.reload.name).to eq("New")
      expect(faction.reload.public_description).to eq("Updated")
    end

    it "re-renders the form on validation failure" do
      patch "/campaigns/#{campaign.id}/factions/#{faction.id}",
            params: { faction: { name: "" } }

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  describe "DELETE /campaigns/:campaign_id/factions/:id" do
    let!(:faction) { create(:faction, campaign: campaign) }

    before { sign_in user }

    it "deletes the faction and redirects to the factions index" do
      expect {
        delete "/campaigns/#{campaign.id}/factions/#{faction.id}"
      }.to change { campaign.factions.count }.by(-1)

      expect(response).to redirect_to("/campaigns/#{campaign.id}/factions")
    end
  end

  describe "tenant scoping" do
    let(:other_campaign) { create(:campaign, user: other_user) }
    let!(:faction) { create(:faction, campaign: other_campaign) }

    before { sign_in user }

    it "404s when accessing another user's faction" do
      get "/campaigns/#{other_campaign.id}/factions/#{faction.id}"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /campaigns/:campaign_id/factions (index)" do
    before { sign_in user }

    it "renders the factions index page" do
      get "/campaigns/#{campaign.id}/factions"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Factions")
      expect(response.body).to include(campaign.name)
    end
  end
end
