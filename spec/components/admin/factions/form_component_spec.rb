require "rails_helper"

RSpec.describe Admin::Factions::FormComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }

  describe "for a new faction" do
    let(:faction) { campaign.factions.build }

    it "renders the new-faction heading and Create button" do
      render_inline(described_class.new(campaign: campaign, faction: faction))

      expect(page).to have_text(/new faction/i)
      expect(page).to have_button("Create faction")
    end

    it "posts to admin_campaign_factions_path" do
      render_inline(described_class.new(campaign: campaign, faction: faction))

      expect(page).to have_css(
        "form[action='#{admin_campaign_factions_path(campaign)}'][method='post']"
      )
    end
  end

  describe "for an existing faction" do
    let(:faction) { create(:faction, campaign: campaign, name: "Existing", public_description: "Existing description") }

    it "renders the edit-faction heading and Update button" do
      render_inline(described_class.new(campaign: campaign, faction: faction))

      expect(page).to have_text(/edit faction/i)
      expect(page).to have_button("Update faction")
      expect(page).to have_field("Name", with: "Existing")
      expect(page).to have_field("Public description", with: "Existing description")
    end
  end

  describe "with validation errors" do
    let(:faction) do
      f = campaign.factions.build(name: "")
      f.valid?
      f
    end

    it "renders inline error messages" do
      render_inline(described_class.new(campaign: campaign, faction: faction))

      expect(page).to have_text(/can't be blank/i)
    end
  end
end
