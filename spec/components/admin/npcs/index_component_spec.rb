require "rails_helper"

RSpec.describe Admin::Npcs::IndexComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }

  it "renders the NPCs heading and a New NPC link" do
    render_inline(described_class.new(campaign: campaign, npcs: campaign.npcs))

    expect(page).to have_text("NPCs")
    expect(page).to have_link("New NPC", href: new_admin_campaign_npc_path(campaign))
  end

  it "renders the empty-state when no NPCs exist" do
    render_inline(described_class.new(campaign: campaign, npcs: campaign.npcs))

    expect(page).to have_text("No NPCs yet")
  end

  it "renders one row per NPC when NPCs exist" do
    create(:npc, campaign: campaign, name: "Old Mara")
    create(:npc, campaign: campaign, name: "Jorath")

    render_inline(described_class.new(campaign: campaign, npcs: campaign.npcs.order(:name)))

    expect(page).to have_link("Old Mara")
    expect(page).to have_link("Jorath")
  end

  it "renders the campaign header" do
    render_inline(described_class.new(campaign: campaign, npcs: campaign.npcs))

    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
  end

  it "renders the tabs with NPCs active" do
    render_inline(described_class.new(campaign: campaign, npcs: campaign.npcs))

    expect(page).to have_css("a.border-slate-100", text: "NPCs")
  end
end
