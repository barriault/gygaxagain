require "rails_helper"

RSpec.describe Narrator::SceneManifest do
  let(:campaign) { create(:campaign) }
  let!(:cemetery)     { create(:scene, campaign:, title: "Cemetery & Tomb Approach", summary: "A weathered path.", position: 1) }
  let!(:entrance)     { create(:scene, campaign:, title: "Entrance Hall", summary: "Sarcophagi line three walls.", position: 2) }
  let!(:office)       { create(:scene, campaign:, title: "Office of Records", summary: "Shelves of ledgers.", position: 3) }
  let!(:cemetery_secret) { create(:scene_secret, scene: cemetery, label: "Hidden", content: "ghost weeps at midnight") }

  describe ".text_for" do
    subject(:text) { described_class.text_for(campaign) }

    it "lists every scene in position order" do
      expect(text).to match(/Cemetery & Tomb Approach.*Entrance Hall.*Office of Records/m)
    end

    it "includes each scene's slug as a [[scene:<slug>]] marker example" do
      expect(text).to include("[[scene:cemetery-tomb-approach]]")
      expect(text).to include("[[scene:entrance-hall]]")
      expect(text).to include("[[scene:office-of-records]]")
    end

    it "includes each scene's summary" do
      expect(text).to include("A weathered path.")
      expect(text).to include("Sarcophagi line three walls.")
    end

    it "does not leak any scene's secrets" do
      expect(text).not_to leak_secrets_of(cemetery)
    end

    it "renders an empty manifest gracefully when the campaign has no scenes" do
      empty_campaign = create(:campaign)
      expect(described_class.text_for(empty_campaign)).to include("(no scenes defined yet)")
    end
  end
end
