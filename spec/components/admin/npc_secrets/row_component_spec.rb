require "rails_helper"

RSpec.describe Admin::NpcSecrets::RowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:npc)      { create(:npc, campaign: campaign) }
  let(:secret)   { create(:npc_secret, npc: npc, label: "True name", content: "Born Marabelle of the Greyfens.") }

  it "renders the label as a link to the secret's show page" do
    render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

    expect(page).to have_link("True name", href: admin_campaign_npc_npc_secret_path(campaign, npc, secret))
  end

  it "renders a truncated content preview" do
    render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

    expect(page).to have_text("Born Marabelle of the Greyfens.")
  end

  it "renders Edit and Delete affordances" do
    render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

    expect(page).to have_link("Edit", href: edit_admin_campaign_npc_npc_secret_path(campaign, npc, secret))
    expect(page).to have_button("Delete")
  end
end
