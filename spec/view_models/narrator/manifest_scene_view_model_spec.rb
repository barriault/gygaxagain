require "rails_helper"

RSpec.describe Narrator::ManifestSceneViewModel, type: :view_model do
  let(:scene) { create(:scene, title: "Entrance Hall", summary: "The antechamber inside the tomb.") }

  before { create(:scene_secret, scene:, label: "Encounter", content: "2 skeletons rush") }

  it "exposes slug, title, summary, and position" do
    vm = described_class.new(scene)
    expect(vm.slug).to eq(scene.slug)
    expect(vm.title).to eq("Entrance Hall")
    expect(vm.summary).to eq("The antechamber inside the tomb.")
    expect(vm.position).to eq(scene.position)
  end

  it "does not expose scene_secrets (structural)" do
    expect(described_class).not_to expose_attrs_via(:scene_secrets)
  end

  it "does not leak scene secrets (dynamic)" do
    vm = described_class.new(scene)
    expect(vm).not_to leak_secrets_of(scene)
  end
end
