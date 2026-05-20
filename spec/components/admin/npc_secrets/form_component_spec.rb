require "rails_helper"

RSpec.describe Admin::NpcSecrets::FormComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:npc)      { create(:npc, campaign: campaign) }

  describe "for a new secret" do
    let(:secret) { npc.secrets.build }

    it "renders the new heading and Create button" do
      render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

      expect(page).to have_text("New NPC secret")
      expect(page).to have_button("Create")
    end

    it "posts to admin_campaign_npc_npc_secrets_path" do
      render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

      expect(page).to have_css(
        "form[action='#{admin_campaign_npc_npc_secrets_path(campaign, npc)}'][method='post']"
      )
    end
  end

  describe "for an existing secret" do
    let(:secret) { create(:npc_secret, npc: npc, label: "Old label", content: "Old content") }

    it "renders the edit heading and Save button with prefilled fields" do
      render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

      expect(page).to have_text("Edit NPC secret")
      expect(page).to have_button("Save")
      expect(page).to have_field("Label", with: "Old label")
      expect(page).to have_field("Content", with: "Old content")
    end
  end

  describe "with validation errors" do
    let(:secret) do
      s = npc.secrets.build(label: "", content: "")
      s.valid?
      s
    end

    it "renders inline error messages" do
      render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

      expect(page).to have_text("can't be blank")
    end
  end
end
