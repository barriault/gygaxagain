require "rails_helper"

RSpec.describe Admin::Campaigns::HeaderComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign, name: "The Drowned Goose", description: "Solo D&D in the dockyards.") }

  it "renders the campaign name" do
    render_inline(described_class.new(campaign: campaign))

    expect(page).to have_text("The Drowned Goose")
  end

  it "renders the description when present" do
    render_inline(described_class.new(campaign: campaign))

    expect(page).to have_text("Solo D&D in the dockyards.")
  end

  it "omits the description block when the campaign has no description" do
    campaign.update!(description: nil)

    render_inline(described_class.new(campaign: campaign))

    expect(page).not_to have_text("Solo D&D")
  end

  it "renders an Edit link to the campaign edit page" do
    render_inline(described_class.new(campaign: campaign))

    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
  end

  it "renders a Delete button targeting the campaign with turbo_confirm" do
    render_inline(described_class.new(campaign: campaign))

    expect(page).to have_css(
      "form[action='#{admin_campaign_path(campaign)}'][method='post']"
    )
    expect(page).to have_button("Delete")
  end
end
