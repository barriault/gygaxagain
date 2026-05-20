require "rails_helper"

RSpec.describe "Admin::FactionSecrets", type: :request do
  before { host! "admin.gygaxagain.com" }

  let(:user)     { create(:user) }
  let(:campaign) { create(:campaign, user: user) }
  let(:faction)  { create(:faction, campaign: campaign) }

  describe "authenticated" do
    before { sign_in user }

    it "GET new renders the form" do
      get "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets/new"
      expect(response).to be_ok
      expect(response.body).to include("New faction secret")
    end

    it "POST creates and redirects to the faction show" do
      expect {
        post "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets",
             params: { faction_secret: { label: "Funding", content: "Backed by the Iron Crown." } }
      }.to change { faction.secrets.count }.by(1)

      expect(response).to redirect_to("/campaigns/#{campaign.id}/factions/#{faction.id}")
    end

    it "POST re-renders on validation failure" do
      post "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets",
           params: { faction_secret: { label: "", content: "" } }

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "GET show renders the secret detail" do
      secret = create(:faction_secret, faction: faction, label: "Funding", content: "Hidden truth.")

      get "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets/#{secret.id}"

      expect(response).to be_ok
      expect(response.body).to include("Funding")
      expect(response.body).to include("Hidden truth.")
    end

    it "GET edit renders the form prefilled" do
      secret = create(:faction_secret, faction: faction, label: "Funding")

      get "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets/#{secret.id}/edit"

      expect(response).to be_ok
      expect(response.body).to include("Edit faction secret")
      expect(response.body).to include("Funding")
    end

    it "PATCH updates and redirects to the faction show" do
      secret = create(:faction_secret, faction: faction)

      patch "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets/#{secret.id}",
            params: { faction_secret: { content: "updated content" } }

      expect(response).to redirect_to("/campaigns/#{campaign.id}/factions/#{faction.id}")
      expect(secret.reload.content).to eq("updated content")
    end

    it "DELETE destroys and redirects to the faction show" do
      secret = create(:faction_secret, faction: faction)

      expect {
        delete "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets/#{secret.id}"
      }.to change { faction.secrets.count }.by(-1)

      expect(response).to redirect_to("/campaigns/#{campaign.id}/factions/#{faction.id}")
    end

    it "404s when accessing another user's faction" do
      other_user = create(:user)
      other_campaign = create(:campaign, user: other_user)
      other_faction = create(:faction, campaign: other_campaign)

      get "/campaigns/#{other_campaign.id}/factions/#{other_faction.id}/faction_secrets/new"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "unauthenticated" do
    it "redirects to apex sign-in" do
      get "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets/new"
      expect(response).to have_http_status(:found)
      expect(response.location).to include("gygaxagain.com/users/sign_in")
    end
  end
end
