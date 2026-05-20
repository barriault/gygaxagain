require "rails_helper"

RSpec.describe "Admin::Npcs", type: :request do
  before { host! "admin.gygaxagain.com" }

  let(:user) { create(:user) }
  let(:other_user) { create(:user) }
  let(:campaign) { create(:campaign, user: user) }

  describe "GET /campaigns/:campaign_id/npcs/new" do
    context "authenticated" do
      before { sign_in user }

      it "renders the new-NPC form" do
        get "/campaigns/#{campaign.id}/npcs/new"

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("New NPC")
      end
    end

    context "unauthenticated" do
      it "redirects to apex sign-in" do
        get "/campaigns/#{campaign.id}/npcs/new"
        expect(response).to have_http_status(:found)
        expect(response.location).to include("gygaxagain.com/users/sign_in")
      end
    end
  end

  describe "POST /campaigns/:campaign_id/npcs" do
    before { sign_in user }

    it "creates the NPC and redirects to its show page" do
      expect {
        post "/campaigns/#{campaign.id}/npcs",
             params: { npc: { name: "Old Mara", location: "The docks", public_description: "Innkeeper." } }
      }.to change { campaign.npcs.count }.by(1)

      npc = campaign.npcs.last
      expect(response).to redirect_to("/campaigns/#{campaign.id}/npcs/#{npc.id}")
    end

    it "re-renders the form on validation failure" do
      post "/campaigns/#{campaign.id}/npcs",
           params: { npc: { name: "" } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("can&#39;t be blank").or include("can't be blank")
    end
  end

  describe "GET /campaigns/:campaign_id/npcs/:id" do
    let!(:npc) { create(:npc, campaign: campaign, name: "Old Mara") }

    before { sign_in user }

    it "renders the NPC show page with secrets section" do
      get "/campaigns/#{campaign.id}/npcs/#{npc.id}"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Old Mara")
      expect(response.body).to include("No secrets yet")
    end
  end

  describe "GET /campaigns/:campaign_id/npcs/:id/edit" do
    let!(:npc) { create(:npc, campaign: campaign, name: "Existing") }

    before { sign_in user }

    it "renders the edit form prefilled" do
      get "/campaigns/#{campaign.id}/npcs/#{npc.id}/edit"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Edit NPC")
      expect(response.body).to include("Existing")
    end
  end

  describe "PATCH /campaigns/:campaign_id/npcs/:id" do
    let!(:npc) { create(:npc, campaign: campaign, name: "Old") }

    before { sign_in user }

    it "updates the NPC and redirects to its show page" do
      patch "/campaigns/#{campaign.id}/npcs/#{npc.id}",
            params: { npc: { name: "New", location: "Updated", public_description: "Updated" } }

      expect(response).to redirect_to("/campaigns/#{campaign.id}/npcs/#{npc.id}")
      expect(npc.reload.name).to eq("New")
      expect(npc.reload.location).to eq("Updated")
    end

    it "re-renders the form on validation failure" do
      patch "/campaigns/#{campaign.id}/npcs/#{npc.id}",
            params: { npc: { name: "" } }

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  describe "DELETE /campaigns/:campaign_id/npcs/:id" do
    let!(:npc) { create(:npc, campaign: campaign) }

    before { sign_in user }

    it "deletes the NPC and redirects to the campaign show page" do
      expect {
        delete "/campaigns/#{campaign.id}/npcs/#{npc.id}"
      }.to change { campaign.npcs.count }.by(-1)

      expect(response).to redirect_to("/campaigns/#{campaign.id}")
    end
  end

  describe "tenant scoping" do
    let(:other_campaign) { create(:campaign, user: other_user) }
    let!(:npc) { create(:npc, campaign: other_campaign) }

    before { sign_in user }

    it "404s when accessing another user's NPC" do
      get "/campaigns/#{other_campaign.id}/npcs/#{npc.id}"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /campaigns/:campaign_id/npcs (index)" do
    before { sign_in user }

    it "renders the NPCs index page" do
      get "/campaigns/#{campaign.id}/npcs"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("NPCs")
      expect(response.body).to include(campaign.name)
    end
  end
end
