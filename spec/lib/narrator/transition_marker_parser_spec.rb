require "rails_helper"

RSpec.describe Narrator::TransitionMarkerParser do
  let(:campaign)    { create(:campaign) }
  let!(:current)    { create(:scene, campaign:, title: "Cemetery") }
  let!(:entrance)   { create(:scene, campaign:, title: "Entrance Hall") }

  describe ".parse" do
    it "returns the target scene when a valid marker is at end-of-text" do
      text = "You turn and head down the corridor toward the entrance hall.\n\n[[scene:entrance-hall]]"
      result = described_class.parse(text, current_scene: current, campaign: campaign)
      expect(result).to eq(entrance)
    end

    it "returns nil when there is no marker" do
      result = described_class.parse("Just some narration.", current_scene: current, campaign: campaign)
      expect(result).to be_nil
    end

    it "returns nil when the slug doesn't match any scene in this campaign" do
      result = described_class.parse("Step out [[scene:nowhere]]", current_scene: current, campaign: campaign)
      expect(result).to be_nil
    end

    it "is scoped to campaign — a slug match in another campaign does not resolve" do
      other = create(:scene, campaign: create(:campaign), title: "Entrance Hall")
      result = described_class.parse("Step out [[scene:entrance-hall]]", current_scene: current, campaign: campaign)
      expect(result).to eq(entrance)
      expect(result).not_to eq(other)
    end

    it "returns nil when the marker points at the current scene (self-target)" do
      result = described_class.parse("Stay put [[scene:cemetery]]", current_scene: current, campaign: campaign)
      expect(result).to be_nil
    end

    it "matches when the marker is on its own line after a paragraph break" do
      text = "First paragraph.\n\nThe party departs.\n\n[[scene:entrance-hall]]"
      result = described_class.parse(text, current_scene: current, campaign: campaign)
      expect(result).to eq(entrance)
    end

    it "ignores a marker that appears mid-text (before the final paragraph break)" do
      # The discipline prompt says marker goes at end-of-response. We don't honor
      # mid-text markers — they're more likely to be the narrator quoting an example.
      text = "An aside [[scene:entrance-hall]] mentioned earlier.\n\nNow narrate normally."
      result = described_class.parse(text, current_scene: current, campaign: campaign)
      expect(result).to be_nil
    end
  end
end
