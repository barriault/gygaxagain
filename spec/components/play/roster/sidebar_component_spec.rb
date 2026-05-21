require "rails_helper"

RSpec.describe Play::Roster::SidebarComponent, type: :component do
  let(:scene)    { create(:scene) }
  let!(:aragorn) { create(:player_character, campaign: scene.campaign, name: "Aragorn", role: "pc").tap { scene.campaign.update!(main_character: _1) } }
  let!(:caine)   { create(:player_character, campaign: scene.campaign, name: "Caine", role: "companion") }

  it "renders PCs and Companions sections with names" do
    rendered = render_inline(described_class.new(scene: scene))
    expect(rendered.to_s).to include("PCs")
    expect(rendered.to_s).to include("Aragorn")
    expect(rendered.to_s).to include("Companions")
    expect(rendered.to_s).to include("Caine")
  end

  it "marks main PC with ★" do
    rendered = render_inline(described_class.new(scene: scene))
    expect(rendered.to_s).to include("★")
  end

  describe "drawer attributes" do
    it "renders the aside as the party-drawer panel target" do
      rendered = render_inline(described_class.new(scene: scene))
      aside = rendered.css("aside.roster").first
      expect(aside).not_to be_nil
      expect(aside["data-party-drawer-target"]).to eq("panel")
      expect(aside["data-open"]).to eq("false")
    end

    it "applies mobile drawer positioning by default and md: overrides for desktop" do
      rendered = render_inline(described_class.new(scene: scene))
      aside = rendered.css("aside.roster").first
      classes = aside["class"]
      # Mobile (base) classes:
      expect(classes).to include("fixed", "inset-y-0", "right-0", "z-30", "translate-x-full", "transition-transform")
      # data-attribute variant for the open state:
      expect(classes).to include("data-[open=true]:translate-x-0")
      # Desktop overrides:
      expect(classes).to include("md:sticky", "md:top-32", "md:inset-y-auto", "md:right-auto", "md:w-64", "md:translate-x-0", "md:transition-none")
    end

    it "renders a backdrop sibling targeted by party-drawer" do
      rendered = render_inline(described_class.new(scene: scene))
      backdrop = rendered.css("[data-party-drawer-target='backdrop']").first
      expect(backdrop).not_to be_nil
      expect(backdrop["class"]).to include("md:hidden", "fixed", "inset-0", "z-20", "data-[open=true]:block")
      expect(backdrop["data-action"]).to include("click->party-drawer#close")
    end

    it "marks the backdrop as decorative for assistive tech" do
      rendered = render_inline(described_class.new(scene: scene))
      backdrop = rendered.css("[data-party-drawer-target='backdrop']").first
      expect(backdrop["aria-hidden"]).to eq("true")
    end
  end

  describe "asymmetry" do
    before do
      create(:faction_secret, faction: create(:faction, campaign: scene.campaign), content: "xfaction-secret-xhidden")
      # Also test that PC notes don't leak — store sensitive notes
      aragorn.update!(notes: "SECRET DM NOTE")
    end

    it "does not leak secrets of related records (faction)" do
      rendered = render_inline(described_class.new(scene: scene))
      expect(rendered.to_s).not_to leak_secrets_of(*Faction.all)
    end

    it "does not leak PC notes (DM-only)" do
      rendered = render_inline(described_class.new(scene: scene))
      expect(rendered.to_s).not_to include("SECRET DM NOTE")
    end
  end
end
