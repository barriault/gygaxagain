require "rails_helper"

RSpec.describe Admin::Npcs::FormComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }

  describe "for a new NPC" do
    let(:npc) { campaign.npcs.build }

    it "renders the new-NPC heading and Create button" do
      render_inline(described_class.new(campaign: campaign, npc: npc))

      expect(page).to have_text("New NPC")
      expect(page).to have_button("Create NPC")
    end

    it "posts to admin_campaign_npcs_path" do
      render_inline(described_class.new(campaign: campaign, npc: npc))

      expect(page).to have_css(
        "form[action='#{admin_campaign_npcs_path(campaign)}'][method='post']"
      )
    end
  end

  describe "for an existing NPC" do
    let(:npc) { create(:npc, campaign: campaign, name: "Old Mara", public_description: "Innkeeper.", location: "The docks") }

    it "renders the edit-NPC heading, Update button, and prefilled fields" do
      render_inline(described_class.new(campaign: campaign, npc: npc))

      expect(page).to have_text("Edit NPC")
      expect(page).to have_button("Update NPC")
      expect(page).to have_field("Name", with: "Old Mara")
      expect(page).to have_field("Public description", with: "Innkeeper.")
      expect(page).to have_field("Location", with: "The docks")
    end
  end

  describe "with validation errors" do
    let(:npc) do
      n = campaign.npcs.build(name: "")
      n.valid?
      n
    end

    it "renders inline error messages" do
      render_inline(described_class.new(campaign: campaign, npc: npc))

      expect(page).to have_text("can't be blank")
    end
  end
end
