require "rails_helper"

RSpec.describe Admin::NpcSecrets::ShowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:npc)      { create(:npc, campaign: campaign, name: "Old Mara") }
  let(:secret)   { create(:npc_secret, npc: npc, label: "True name", content: "Born Marabelle of the Greyfens.") }

  it "renders the secret's label, content, and parent NPC" do
    render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

    expect(page).to have_text("True name")
    expect(page).to have_text("Born Marabelle of the Greyfens.")
    expect(page).to have_text("Old Mara")
  end

  it "renders Edit and Delete affordances" do
    render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

    expect(page).to have_link("Edit", href: edit_admin_campaign_npc_npc_secret_path(campaign, npc, secret))
    expect(page).to have_button("Delete")
  end

  it "renders the campaign header and tabs with NPCs active" do
    render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
    expect(page).to have_css("a.border-slate-100", text: "NPCs")
  end
end
