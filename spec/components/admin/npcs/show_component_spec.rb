require "rails_helper"

RSpec.describe Admin::Npcs::ShowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:npc)      { create(:npc, campaign: campaign, name: "Old Mara", public_description: "Innkeeper at the Drowned Goose.", location: "The docks") }

  it "renders the NPC name, location, and public description" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_text("Old Mara")
    expect(page).to have_text("The docks")
    expect(page).to have_text("Innkeeper at the Drowned Goose.")
  end

  it "renders Edit and Delete affordances on the NPC" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_link("Edit NPC", href: edit_admin_campaign_npc_path(campaign, npc))
    expect(page).to have_button("Delete NPC")
  end

  it "renders the empty-state when the NPC has no secrets" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_text("No secrets yet")
    expect(page).to have_link("New secret", href: new_admin_campaign_npc_npc_secret_path(campaign, npc))
  end

  it "renders one row per secret when secrets exist" do
    secret_a = create(:npc_secret, npc: npc, label: "True name")
    secret_b = create(:npc_secret, npc: npc, label: "Allegiance")

    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_link("True name", href: admin_campaign_npc_npc_secret_path(campaign, npc, secret_a))
    expect(page).to have_link("Allegiance", href: admin_campaign_npc_npc_secret_path(campaign, npc, secret_b))
  end

  it "renders the campaign header" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
  end

  it "renders the tabs with NPCs active" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_css("a.border-slate-100", text: "NPCs")
  end
end
