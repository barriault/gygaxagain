require "rails_helper"

RSpec.describe "Phase 6 play surface (end-to-end)", type: :system do
  before { driven_by :rack_test }

  let(:password) { "correct horse battery staple" }
  let!(:user) { create(:user, password: password, password_confirmation: password) }
  let!(:campaign) { create(:campaign, user: user, name: "Curse of Strahd") }

  # Pre-condition: set last_played_campaign_id so that after_sign_in_path_for
  # redirects directly to the campaign play page (scene picker/placeholder)
  # rather than the generic campaign picker.  Without this, the redirect lands
  # on gygaxagain.com/campaigns (the picker) because last_played_campaign_id
  # is nil and the user has exactly one campaign.
  before do
    user.update!(last_played_campaign_id: campaign.id)
  end

  it "lets a user create a scene in admin and then play it" do
    # Sign in on apex.
    Capybara.app_host = "http://gygaxagain.com"
    visit "/users/sign_in"
    fill_in "Email", with: user.email
    fill_in "Password", with: password
    click_button "Log in"

    # With last_played_campaign_id set, the user lands on the play subdomain's
    # campaign play page — which shows the placeholder because no scenes exist yet.
    expect(current_url).to include("gygaxagain.com/campaigns/#{campaign.id}/play")
    expect(page).to have_text(/no scenes yet/i)

    # Navigate to admin to create a scene.
    Capybara.app_host = "http://admin.gygaxagain.com"
    visit "/campaigns"
    click_link "Curse of Strahd"

    # Now on the campaign show page.
    expect(current_url).to include("admin.gygaxagain.com/campaigns/#{campaign.id}")
    expect(page).to have_text("Curse of Strahd")
    expect(page).to have_text(/no scenes yet/i)

    # Create a scene.
    click_link "New scene"
    fill_in "Title", with: "Tavern at Dusk"
    fill_in "Summary", with: "Rainy, quiet."
    click_button "Create scene"

    # Redirected back to the campaign show page; sees the new scene.
    expect(current_url).to include("admin.gygaxagain.com/campaigns/#{campaign.id}")
    expect(page).to have_text("Tavern at Dusk")
    expect(page).to have_text("Rainy, quiet.")

    # Set the new scene as the campaign's start scene so that the play
    # surface's auto-resume redirect lands on it (commit bb7d9a7 removed
    # the "Choose a scene" picker; CampaignsController#play now redirects
    # directly to the start scene or renders a placeholder when none is set).
    tavern = Scene.find_by!(title: "Tavern at Dusk")
    campaign.update!(start_scene_id: tavern.id)

    # Switch to the play subdomain. CampaignsController#play detects the
    # start_scene and redirects directly to the scene's play page.
    Capybara.app_host = "http://gygaxagain.com"
    visit "/campaigns/#{campaign.id}/play"

    # Redirected straight to the scene play page — no picker shown.
    expect(current_url).to match(%r{gygaxagain\.com/campaigns/#{campaign.id}/scenes/#{tavern.id}/play})
    expect(page).to have_text("Tavern at Dusk")

    # ScenesController#play calls fire_framing_if_needed, which creates a
    # streaming narration event (text: "", status: "streaming") and enqueues
    # NarrationJob. Because the test adapter doesn't run jobs, the narration
    # stays in streaming state but IS present in the log — the empty-state
    # placeholder is therefore NOT shown. Verify the scene summary is visible
    # (confirms we're on the correct scene play page).
    expect(page).to have_text("Rainy, quiet.")
  end
end
