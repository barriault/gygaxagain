require "rails_helper"

RSpec.describe "Desktop play layout regression", type: :system, js: true do
  let(:user) { create(:user) }
  let!(:campaign) { create(:campaign, user: user, name: "Test Run") }
  let!(:scene) { create(:scene, campaign: campaign, title: "The Tavern", summary: "A noisy hall.") }
  let!(:main_pc) do
    create(:player_character, campaign: campaign, name: "Aldric", role: "pc").tap do |pc|
      campaign.update!(main_character: pc)
    end
  end

  before do
    create(:event, scene: scene, kind: "narration", turn_number: 0,
           payload: { "text" => "The bartender polishes a mug. What do you do?",
                      "status" => "complete", "trigger" => "framing" })
    Capybara.app_host = "http://lvh.me"
    sign_in user
  end

  after do
    Capybara.app_host = "http://gygaxagain.com"
  end

  it "renders the two-column layout with inline Reset and no mobile-only buttons" do
    # Default selenium chrome window is 1400x1000 per spec/support/capybara.rb — desktop.
    visit play_campaign_scene_path(campaign, scene)

    # Roster sidebar visible inline (md:sticky overrides the mobile fixed).
    expect(page).to have_selector("aside.roster")
    aside_position = page.evaluate_script("getComputedStyle(document.querySelector('aside.roster')).position")
    expect(aside_position).to eq("sticky")

    # Inline Reset button visible.
    expect(page).to have_button("Reset scene")

    # Mobile-only affordances not visible.
    expect(page).to have_no_css("button[aria-label='Party roster']", visible: true)
    expect(page).to have_no_css("button[aria-label='Scene actions']", visible: true)
    expect(page).to have_no_css("nav button[aria-label='Menu']", visible: true)

    # Desktop nav inline links visible.
    expect(page).to have_link("Admin")
  end
end
