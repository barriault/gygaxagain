require "rails_helper"

RSpec.describe Play::Scenes::PlayComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign, name: "Curse of Strahd") }
  let(:scene)    { create(:scene, campaign: campaign, title: "Tavern at Dusk", summary: "Rainy.") }

  it "renders the campaign name as a small header" do
    render_inline(described_class.new(scene: scene))

    expect(page).to have_text("Curse of Strahd")
  end

  it "renders the scene title as a large header" do
    render_inline(described_class.new(scene: scene))

    expect(page).to have_text("Tavern at Dusk")
  end

  it "renders the scene summary if present" do
    render_inline(described_class.new(scene: scene))

    expect(page).to have_text("Rainy.")
  end

  it "renders the log component (empty state for a fresh scene)" do
    render_inline(described_class.new(scene: scene))

    expect(page).to have_text(/the scene is set/i)
  end

  describe "Phase 9.1 layout" do
    let(:scene) { create(:scene) }
    let!(:pc) { create(:player_character, campaign: scene.campaign, name: "Aragorn", role: "pc").tap { scene.campaign.update!(main_character: _1) } }

    it "renders the composer" do
      rendered = render_inline(described_class.new(scene: scene))
      expect(rendered.to_s).to include("composer")
    end

    it "renders the roster sidebar" do
      rendered = render_inline(described_class.new(scene: scene))
      expect(rendered.to_s).to include("roster")
    end

    it "does not render the legacy 'Scenes ▾' button" do
      rendered = render_inline(described_class.new(scene: scene)).to_html
      expect(rendered).not_to include("Scenes ▾")
    end

    # dice_chip_controller.js does `this.element.closest("[data-scene-id]")` —
    # the chip lives inside the log subtree, the composer is a sibling, so the
    # IDs must hang on a common ancestor or the click handler aborts.
    it "exposes data-scene-id and data-campaign-id on a common ancestor of the log and composer" do
      rendered = render_inline(described_class.new(scene: scene))
      ancestor = rendered.css("[data-scene-id='#{scene.id}'][data-campaign-id='#{scene.campaign_id}']").first
      expect(ancestor).not_to be_nil, "expected a wrapper carrying scene_id and campaign_id"
      expect(ancestor.css("[data-controller~='chat-composer']")).not_to be_empty
      expect(ancestor.text).to match(/the scene is set/i) # log is inside too
    end
  end

  describe "mobile header" do
    let(:scene) { create(:scene) }
    let!(:pc) { create(:player_character, campaign: scene.campaign, name: "Aragorn", role: "pc").tap { scene.campaign.update!(main_character: _1) } }

    it "scopes party-drawer on the outer wrapper" do
      rendered = render_inline(described_class.new(scene: scene))
      wrapper = rendered.css("[data-scene-id]").first
      expect(wrapper["data-controller"]).to include("party-drawer")
    end

    it "renders the party-drawer toggle as mobile-only" do
      rendered = render_inline(described_class.new(scene: scene))
      btn = rendered.css("header.play-header button[aria-label='Party roster']").first
      expect(btn).not_to be_nil
      expect(btn["class"]).to include("md:hidden")
      expect(btn["data-action"]).to include("party-drawer#toggle")
    end

    it "renders the overflow menu as mobile-only with Reset inside" do
      rendered = render_inline(described_class.new(scene: scene))
      menu = rendered.css("header.play-header [data-controller='overflow-menu']").first
      expect(menu).not_to be_nil
      expect(menu["class"]).to include("md:hidden")
      btn = menu.css("[data-overflow-menu-target='button']").first
      expect(btn).not_to be_nil
      panel = menu.css("[data-overflow-menu-target='panel']").first
      expect(panel).not_to be_nil
      expect(panel["data-open"]).to eq("false")
      expect(panel.text).to match(/Reset scene/)
    end

    it "demotes the inline Reset button to desktop-only" do
      rendered = render_inline(described_class.new(scene: scene)).to_html
      # button_to renders <form class="..."><button>label</button></form>;
      # form: { class: ... } sets the form's class.
      expect(rendered).to match(/<form[^>]*class="[^"]*hidden md:inline-flex[^"]*"[^>]*>\s*<button[^>]*>\s*Reset scene/m)
    end

    it "reflows the play-grid to mobile-first stacking" do
      rendered = render_inline(described_class.new(scene: scene))
      grid = rendered.css(".play-grid").first
      expect(grid).not_to be_nil
      expect(grid["class"]).to include("flex-col", "md:flex-row")
    end

    it "applies mobile horizontal padding to the main stream" do
      rendered = render_inline(described_class.new(scene: scene))
      main = rendered.css("main.play-stream").first
      expect(main["class"]).to include("px-4", "md:px-6")
    end

    it "applies safe-area inset padding to the sticky bottom dock" do
      rendered = render_inline(described_class.new(scene: scene))
      dock = rendered.css("div.sticky.bottom-0").first
      expect(dock).not_to be_nil
      expect(dock["class"]).to include("pb-[env(safe-area-inset-bottom)]")
    end

    it "initial aria-expanded='false' on party drawer toggle" do
      rendered = render_inline(described_class.new(scene: scene))
      btn = rendered.css("button[aria-label='Party roster']").first
      expect(btn["aria-expanded"]).to eq("false")
    end

    it "initial aria-expanded='false' on overflow menu toggle" do
      rendered = render_inline(described_class.new(scene: scene))
      btn = rendered.css("button[aria-label='Scene actions']").first
      expect(btn["aria-expanded"]).to eq("false")
    end
  end

  describe "asymmetry" do
    let(:faction) { create(:faction, campaign: campaign) }
    let(:npc)     { create(:npc, campaign: campaign) }

    before do
      create(:faction_secret, faction: faction, label: "xfaction-secret-xtemple", content: "in the swamp")
      create(:npc_secret,     npc: npc,         label: "true identity", content: "is a doppelganger")
    end

    it "does not leak secrets of related records" do
      rendered = render_inline(described_class.new(scene: scene)).to_s
      expect(rendered).not_to leak_secrets_of(faction, npc)
    end
  end
end
