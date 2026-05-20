require "rails_helper"

RSpec.describe Admin::FactionSecrets::RowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:faction)  { create(:faction, campaign: campaign) }
  let(:secret)   { create(:faction_secret, faction: faction, label: "True allegiance", content: "Secretly funded by the Iron Crown.") }

  it "renders the label as a link to the secret's show page" do
    render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

    expect(page).to have_link("True allegiance", href: admin_campaign_faction_faction_secret_path(campaign, faction, secret))
  end

  it "renders a truncated content preview" do
    render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

    expect(page).to have_text("Secretly funded by the Iron Crown.")
  end

  it "renders Edit and Delete affordances" do
    render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

    expect(page).to have_link("Edit", href: edit_admin_campaign_faction_faction_secret_path(campaign, faction, secret))
    expect(page).to have_button("Delete")
  end
end
