require "rails_helper"

RSpec.describe Admin::Factions::RowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:faction)  { create(:faction, campaign: campaign, name: "Crimson Hand", public_description: "A secretive cabal in the dockyards.") }

  it "renders the faction name as a link to the show page" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_link("Crimson Hand", href: admin_campaign_faction_path(campaign, faction))
  end

  it "renders the public_description preview" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_text("A secretive cabal in the dockyards.")
  end

  it "renders Edit and Delete affordances" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_link("Edit", href: edit_admin_campaign_faction_path(campaign, faction))
    expect(page).to have_button("Delete")
  end
end
