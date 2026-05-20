require "rails_helper"

RSpec.describe Admin::Factions::IndexComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }

  it "renders the Factions heading and a New Faction link" do
    render_inline(described_class.new(campaign: campaign, factions: campaign.factions))

    expect(page).to have_text("Factions")
    expect(page).to have_link("New faction", href: new_admin_campaign_faction_path(campaign))
  end

  it "renders the empty-state when no factions exist" do
    render_inline(described_class.new(campaign: campaign, factions: campaign.factions))

    expect(page).to have_text("No factions yet")
  end

  it "renders one row per faction when factions exist" do
    create(:faction, campaign: campaign, name: "Crimson Hand")
    create(:faction, campaign: campaign, name: "Iron Crown")

    render_inline(described_class.new(campaign: campaign, factions: campaign.factions.order(:name)))

    expect(page).to have_link("Crimson Hand")
    expect(page).to have_link("Iron Crown")
  end

  it "renders the campaign header" do
    render_inline(described_class.new(campaign: campaign, factions: campaign.factions))

    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
  end

  it "renders the tabs with Factions active" do
    render_inline(described_class.new(campaign: campaign, factions: campaign.factions))

    expect(page).to have_css("a.border-slate-100", text: "Factions")
  end
end
