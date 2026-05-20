require "rails_helper"

RSpec.describe Admin::FactionSecrets::ShowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:faction)  { create(:faction, campaign: campaign, name: "Crimson Hand") }
  let(:secret)   { create(:faction_secret, faction: faction, label: "True allegiance", content: "Secretly funded by the Iron Crown.") }

  it "renders the secret's label, content, and parent faction" do
    render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

    expect(page).to have_text("True allegiance")
    expect(page).to have_text("Secretly funded by the Iron Crown.")
    expect(page).to have_text("Crimson Hand")
  end

  it "renders Edit and Delete affordances" do
    render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

    expect(page).to have_link("Edit", href: edit_admin_campaign_faction_faction_secret_path(campaign, faction, secret))
    expect(page).to have_button("Delete")
  end

  it "renders the campaign header and tabs with Factions active" do
    render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
    expect(page).to have_css("a.border-slate-100", text: "Factions")
  end
end
