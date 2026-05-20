require "rails_helper"

RSpec.describe Admin::Campaigns::TabsComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }

  it "renders all four tab links" do
    render_inline(described_class.new(campaign: campaign, active: :scenes))

    expect(page).to have_link("Scenes", href: admin_campaign_scenes_path(campaign))
    expect(page).to have_link("Factions", href: admin_campaign_factions_path(campaign))
    expect(page).to have_link("NPCs", href: admin_campaign_npcs_path(campaign))
    expect(page).to have_link("PCs", href: admin_campaign_player_characters_path(campaign))
  end

  it "marks the active tab with active styling" do
    render_inline(described_class.new(campaign: campaign, active: :factions))

    expect(page).to have_css("a.border-slate-100", text: "Factions")
  end

  it "marks non-active tabs with muted styling" do
    render_inline(described_class.new(campaign: campaign, active: :factions))

    expect(page).to have_css("a.text-slate-400", text: "Scenes")
    expect(page).to have_css("a.text-slate-400", text: "NPCs")
    expect(page).to have_css("a.text-slate-400", text: "PCs")
  end

  it "renders zero counts for an empty campaign" do
    render_inline(described_class.new(campaign: campaign, active: :scenes))

    expect(page).to have_text("Scenes 0")
    expect(page).to have_text("Factions 0")
    expect(page).to have_text("NPCs 0")
    expect(page).to have_text("PCs 0")
  end

  it "renders accurate counts when collections exist" do
    create_list(:scene, 2, campaign: campaign)
    create_list(:faction, 3, campaign: campaign)
    create(:npc, campaign: campaign)
    create_list(:player_character, 4, campaign: campaign)

    render_inline(described_class.new(campaign: campaign, active: :scenes))

    expect(page).to have_text("Scenes 2")
    expect(page).to have_text("Factions 3")
    expect(page).to have_text("NPCs 1")
    expect(page).to have_text("PCs 4")
  end
end
