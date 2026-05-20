require "rails_helper"

RSpec.describe "Admin::NpcSecrets", type: :request do
  before { host! "admin.gygaxagain.com" }

  let(:user)     { create(:user) }
  let(:campaign) { create(:campaign, user: user) }
  let(:npc)      { create(:npc, campaign: campaign) }

  describe "authenticated" do
    before { sign_in user }

    it "GET new renders the form" do
      get "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets/new"
      expect(response).to be_ok
      expect(response.body).to include("New NPC secret")
    end

    it "POST creates and redirects to the NPC show" do
      expect {
        post "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets",
             params: { npc_secret: { label: "True name", content: "Born Marabelle." } }
      }.to change { npc.secrets.count }.by(1)

      expect(response).to redirect_to("/campaigns/#{campaign.id}/npcs/#{npc.id}")
    end

    it "POST re-renders on validation failure" do
      post "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets",
           params: { npc_secret: { label: "", content: "" } }

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "GET show renders the secret detail" do
      secret = create(:npc_secret, npc: npc, label: "True name", content: "Hidden truth.")

      get "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets/#{secret.id}"

      expect(response).to be_ok
      expect(response.body).to include("True name")
      expect(response.body).to include("Hidden truth.")
    end

    it "GET edit renders the form prefilled" do
      secret = create(:npc_secret, npc: npc, label: "True name")

      get "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets/#{secret.id}/edit"

      expect(response).to be_ok
      expect(response.body).to include("Edit NPC secret")
      expect(response.body).to include("True name")
    end

    it "PATCH updates and redirects to the NPC show" do
      secret = create(:npc_secret, npc: npc)

      patch "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets/#{secret.id}",
            params: { npc_secret: { content: "updated content" } }

      expect(response).to redirect_to("/campaigns/#{campaign.id}/npcs/#{npc.id}")
      expect(secret.reload.content).to eq("updated content")
    end

    it "DELETE destroys and redirects to the NPC show" do
      secret = create(:npc_secret, npc: npc)

      expect {
        delete "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets/#{secret.id}"
      }.to change { npc.secrets.count }.by(-1)

      expect(response).to redirect_to("/campaigns/#{campaign.id}/npcs/#{npc.id}")
    end

    it "404s when accessing another user's NPC" do
      other_user = create(:user)
      other_campaign = create(:campaign, user: other_user)
      other_npc = create(:npc, campaign: other_campaign)

      get "/campaigns/#{other_campaign.id}/npcs/#{other_npc.id}/npc_secrets/new"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "unauthenticated" do
    it "redirects to apex sign-in" do
      get "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets/new"
      expect(response).to have_http_status(:found)
      expect(response.location).to include("gygaxagain.com/users/sign_in")
    end
  end
end
