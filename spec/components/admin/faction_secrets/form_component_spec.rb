require "rails_helper"

RSpec.describe Admin::FactionSecrets::FormComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:faction)  { create(:faction, campaign: campaign) }

  describe "for a new secret" do
    let(:secret) { faction.secrets.build }

    it "renders the new heading and Create button" do
      render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

      expect(page).to have_text(/new faction secret/i)
      expect(page).to have_button("Create")
    end

    it "posts to admin_campaign_faction_faction_secrets_path" do
      render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

      expect(page).to have_css(
        "form[action='#{admin_campaign_faction_faction_secrets_path(campaign, faction)}'][method='post']"
      )
    end
  end

  describe "for an existing secret" do
    let(:secret) { create(:faction_secret, faction: faction, label: "Old label", content: "Old content") }

    it "renders the edit heading and Save button with prefilled fields" do
      render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

      expect(page).to have_text(/edit faction secret/i)
      expect(page).to have_button("Save")
      expect(page).to have_field("Label", with: "Old label")
      expect(page).to have_field("Content", with: "Old content")
    end
  end

  describe "with validation errors" do
    let(:secret) do
      s = faction.secrets.build(label: "", content: "")
      s.valid?
      s
    end

    it "renders inline error messages" do
      render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

      expect(page).to have_text(/can't be blank/i)
    end
  end
end
