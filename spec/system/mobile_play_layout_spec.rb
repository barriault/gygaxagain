require "rails_helper"

RSpec.describe "Mobile play layout", type: :system, js: true do
  let(:user) { create(:user) }
  let!(:campaign) { create(:campaign, user: user, name: "Test Run") }
  let!(:scene) { create(:scene, campaign: campaign, title: "The Tavern", summary: "A noisy hall.") }
  let!(:main_pc) do
    create(:player_character, campaign: campaign, name: "Aldric", role: "pc").tap do |pc|
      campaign.update!(main_character: pc)
    end
  end
  let!(:companion) { create(:player_character, campaign: campaign, name: "Goro", role: "companion") }

  before do
    # Pre-seed a completed framing narration so ScenesController#play doesn't
    # fire NarrationJob (which would try to talk to Anthropic during the spec).
    create(:event, scene: scene, kind: "narration", turn_number: 0,
           payload: { "text" => "The bartender polishes a mug. What do you do?",
                      "status" => "complete", "trigger" => "framing" })
    Capybara.app_host = "http://lvh.me"
    sign_in user
  end

  after do
    Capybara.app_host = "http://gygaxagain.com"
  end

  describe "party drawer at 375x667" do
    it "is closed by default" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        expect(page).to have_selector("aside.roster[data-open='false']", visible: :all)
        expect(page).to have_selector("[data-party-drawer-target='backdrop'][data-open='false']", visible: :all)
      end
    end

    it "opens when 👥 is tapped and closes on Escape" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        find("button[aria-label='Party roster']").click
        expect(page).to have_selector("aside.roster[data-open='true']", wait: 2)
        expect(page).to have_selector("[data-party-drawer-target='backdrop'][data-open='true']")

        find("body").send_keys(:escape)
        expect(page).to have_selector("aside.roster[data-open='false']", visible: :all, wait: 2)
      end
    end

    it "closes when the backdrop is clicked" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        find("button[aria-label='Party roster']").click
        expect(page).to have_selector("aside.roster[data-open='true']", wait: 2)

        find("[data-party-drawer-target='backdrop']").click
        expect(page).to have_selector("aside.roster[data-open='false']", visible: :all, wait: 2)
      end
    end
  end

  describe "overflow menu at 375x667" do
    it "is closed by default" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        expect(page).to have_selector("[data-overflow-menu-target='panel'][data-open='false']", visible: :all)
      end
    end

    it "opens on click and closes on Escape" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        find("button[aria-label='Scene actions']").click
        expect(page).to have_selector("[data-overflow-menu-target='panel'][data-open='true']", wait: 2)

        find("body").send_keys(:escape)
        expect(page).to have_selector("[data-overflow-menu-target='panel'][data-open='false']", visible: :all, wait: 2)
      end
    end

    it "closes when clicking outside the menu" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        find("button[aria-label='Scene actions']").click
        expect(page).to have_selector("[data-overflow-menu-target='panel'][data-open='true']")

        find("main.play-stream").click
        expect(page).to have_selector("[data-overflow-menu-target='panel'][data-open='false']", visible: :all, wait: 2)
      end
    end

    it "shows the Reset scene menu item" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        find("button[aria-label='Scene actions']").click
        within("[data-overflow-menu-target='panel']") do
          expect(page).to have_button("Reset scene")
        end
      end
    end
  end

  describe "app nav at 375x667" do
    it "hides Admin and Sign out links by default and shows a ☰ toggle" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        expect(page).to have_selector("nav button[aria-label='Menu']")
        expect(page).to have_selector("nav [data-app-nav-target='panel'][data-open='false']", visible: :all)
      end
    end

    it "opens and closes when the ☰ button is clicked" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        find("nav button[aria-label='Menu']").click
        expect(page).to have_selector("nav [data-app-nav-target='panel'][data-open='true']", wait: 2)

        find("nav button[aria-label='Menu']").click
        expect(page).to have_selector("nav [data-app-nav-target='panel'][data-open='false']", visible: :all, wait: 2)
      end
    end

    it "closes on Escape" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        find("nav button[aria-label='Menu']").click
        expect(page).to have_selector("nav [data-app-nav-target='panel'][data-open='true']")

        find("body").send_keys(:escape)
        expect(page).to have_selector("nav [data-app-nav-target='panel'][data-open='false']", visible: :all, wait: 2)
      end
    end
  end

  describe "stream width at 375x667" do
    it "leaves the narration column at least 340px wide" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        width = page.evaluate_script("document.querySelector('main.play-stream').clientWidth")
        expect(width).to be >= 340
      end
    end
  end
end
