require "rails_helper"

RSpec.describe Admin::Factions::ShowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:faction)  { create(:faction, campaign: campaign, name: "Crimson Hand", public_description: "A secretive cabal.") }

  it "renders the faction name and public description" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_text("Crimson Hand")
    expect(page).to have_text("A secretive cabal.")
  end

  it "renders Edit and Delete affordances on the faction" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_link("Edit faction", href: edit_admin_campaign_faction_path(campaign, faction))
    expect(page).to have_button("Delete faction")
  end

  it "renders the empty-state when the faction has no secrets" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_text(/no secrets yet/i)
    expect(page).to have_link("New secret", href: new_admin_campaign_faction_faction_secret_path(campaign, faction))
  end

  it "renders one row per secret when secrets exist" do
    secret_a = create(:faction_secret, faction: faction, label: "Funding")
    secret_b = create(:faction_secret, faction: faction, label: "True identity")

    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_link("Funding", href: admin_campaign_faction_faction_secret_path(campaign, faction, secret_a))
    expect(page).to have_link("True identity", href: admin_campaign_faction_faction_secret_path(campaign, faction, secret_b))
  end

  it "renders the campaign header" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
  end

  it "renders the tabs with Factions active" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_css("a.border-slate-100", text: "Factions")
  end
end
