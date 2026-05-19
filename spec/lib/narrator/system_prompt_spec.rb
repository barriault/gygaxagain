require "rails_helper"

RSpec.describe Narrator::SystemPrompt do
  describe ".text" do
    it "contains the discipline preamble" do
      expect(described_class.text).to include("A roleplaying game is a conversation.")
    end

    it "contains the three-character-type contract" do
      expect(described_class.text).to include("Player characters (PCs)")
      expect(described_class.text).to include("Companions")
      expect(described_class.text).to include("Non-party characters (NPCs)")
    end

    it "tells the model never to generate the turn marker" do
      expect(described_class.text).to include("never generate")
      expect(described_class.text).to include("[Turn N]")
    end

    it "tells the model to use the dice-chip syntax" do
      expect(described_class.text).to include("[[")
      expect(described_class.text).to include("expression — PC name")
    end

    it "contains placeholder markers for pc_names and companion_names" do
      expect(described_class.text).to include("{pc_names}")
      expect(described_class.text).to include("{companion_names}")
    end
  end

  describe "scene boundaries" do
    subject(:text) { described_class.text }

    it "includes the scene-boundary section" do
      expect(text).to include("# Scene boundaries")
    end

    it "instructs the narrator to emit a [[scene:<slug>]] marker on declared movement" do
      expect(text).to include("[[scene:<slug>]]")
    end

    it "instructs the narrator to stop after the marker without describing the new location" do
      expect(text).to match(/Do not describe the new location/i)
    end

    it "instructs the narrator to refuse out-of-manifest movement" do
      expect(text).to match(/set up the scene in admin/i)
    end

    it "forbids narrator-initiated transitions" do
      expect(text).to match(/never move(s)? the party/i)
    end

    it "forbids narrator-initiated movement explicitly" do
      expect(text).to match(/never move(s)? the party/i)
    end

    it "flags hallucinated room contents as the single most serious failure" do
      expect(text).to match(/single most serious\s+discipline failure/i)
    end

    it "requires a marker for BOTH inbound and outbound scene crossings" do
      expect(text).to match(/applies in BOTH directions/i)
    end

    it "gives an outbound example" do
      expect(text).to include("tomb door")  # from the outbound example sentence
    end

    it "tells the narrator to skip the handoff on a transition turn" do
      expect(text).to match(/instead of writing the handoff/i)
    end
  end
end
