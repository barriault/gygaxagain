require "rails_helper"

RSpec.describe Admin::Npcs::RowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:npc)      { create(:npc, campaign: campaign, name: "Old Mara", public_description: "Innkeeper at the Drowned Goose.", location: "The docks") }

  it "renders the NPC name as a link to the show page" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_link("Old Mara", href: admin_campaign_npc_path(campaign, npc))
  end

  it "renders the public_description preview and location" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_text("Innkeeper at the Drowned Goose.")
    expect(page).to have_text("The docks")
  end

  it "renders Edit and Delete affordances" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_link("Edit", href: edit_admin_campaign_npc_path(campaign, npc))
    expect(page).to have_button("Delete")
  end
end
