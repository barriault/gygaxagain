require "rails_helper"

RSpec.describe Admin::Scenes::IndexComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign, name: "The Drowned Goose") }

  it "renders the campaign header" do
    render_inline(described_class.new(campaign: campaign, scenes: campaign.scenes.order(:position)))

    expect(page).to have_text("The Drowned Goose")
    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
  end

  it "renders the tabs with Scenes active" do
    render_inline(described_class.new(campaign: campaign, scenes: campaign.scenes.order(:position)))

    expect(page).to have_css("a.border-slate-100", text: "Scenes")
    expect(page).to have_css("a.text-slate-400", text: "Factions")
  end

  it "renders the Scenes heading and a New scene link" do
    render_inline(described_class.new(campaign: campaign, scenes: campaign.scenes.order(:position)))

    expect(page).to have_text("Scenes")
    expect(page).to have_link("New scene", href: new_admin_campaign_scene_path(campaign))
  end

  it "renders the empty state when there are no scenes" do
    render_inline(described_class.new(campaign: campaign, scenes: campaign.scenes.order(:position)))

    expect(page).to have_text("No scenes yet")
  end

  it "renders one row per scene when scenes exist" do
    create(:scene, campaign: campaign, title: "Tavern at Dusk")
    create(:scene, campaign: campaign, title: "Dockside Pursuit")

    render_inline(described_class.new(campaign: campaign, scenes: campaign.scenes.order(:position)))

    expect(page).to have_text("Tavern at Dusk")
    expect(page).to have_text("Dockside Pursuit")
  end
end
