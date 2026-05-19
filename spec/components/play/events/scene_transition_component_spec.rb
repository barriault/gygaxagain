require "rails_helper"

RSpec.describe Play::Events::SceneTransitionComponent, type: :component do
  let(:campaign) { create(:campaign) }
  let(:scene)    { create(:scene, campaign: campaign) }
  let(:target_scene) { create(:scene, campaign: campaign, title: "Entrance Hall") }
  let(:event) do
    create(:event, :scene_transition,
           scene: scene,
           payload: {
             "from_scene_id" => scene.id,
             "to_scene_id"   => target_scene.id,
             "reason"        => "narrator_marker"
           },
           occurred_at: 30.seconds.ago)
  end

  it "renders an arrow with the destination scene title" do
    render_inline(described_class.new(event: event))

    expect(page).to have_text("→ Entrance Hall")
  end

  it "does not leak the raw machine reason value" do
    rendered = render_inline(described_class.new(event: event)).to_s

    expect(rendered).not_to include("NARRATOR_MARKER")
    expect(rendered).not_to include("narrator_marker")
  end

  it "falls back to a generic label when the destination scene is missing" do
    orphan = create(:event, :scene_transition,
                    scene: scene,
                    payload: { "from_scene_id" => scene.id, "to_scene_id" => nil, "reason" => "narrator_marker" },
                    occurred_at: 30.seconds.ago)

    render_inline(described_class.new(event: orphan))

    expect(page).to have_text("(transition)")
  end

  it "renders a relative timestamp" do
    render_inline(described_class.new(event: event))

    expect(page).to have_text(/ago/)
  end

  describe "asymmetry" do
    let(:faction) { create(:faction, campaign: campaign) }
    let(:npc)     { create(:npc, campaign: campaign) }

    before do
      create(:faction_secret, faction: faction, label: "hidden temple", content: "in the swamp")
      create(:npc_secret,     npc: npc,         label: "true identity", content: "is a doppelganger")
    end

    it "does not leak secrets of related records" do
      rendered = render_inline(described_class.new(event: event)).to_s
      expect(rendered).not_to leak_secrets_of(faction, npc)
    end
  end
end
