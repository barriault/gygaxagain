require "rails_helper"

RSpec.describe NarrationSyncHelpers do
  include NarrationSyncHelpers

  let(:user)     { create(:user) }
  let(:campaign) { create(:campaign, user: user) }
  let(:scene)    { create(:scene, campaign: campaign) }

  describe "#wait_for_latest_narration_complete!" do
    it "returns immediately when the latest narration event is already complete" do
      event = create(:event, scene: scene, kind: "narration",
                     payload: { "text" => "done", "status" => "complete" })

      result = wait_for_latest_narration_complete!(scene: scene, timeout: 1)

      expect(result).to eq(event)
    end

    it "returns when the latest narration event is errored" do
      event = create(:event, scene: scene, kind: "narration",
                     payload: { "text" => "boom", "status" => "errored" })

      result = wait_for_latest_narration_complete!(scene: scene, timeout: 1)

      expect(result).to eq(event)
    end

    it "returns the latest narration event by id when it is terminal" do
      create(:event, scene: scene, kind: "narration",
             payload: { "text" => "old", "status" => "errored" })
      latest = create(:event, scene: scene, kind: "narration",
                      payload: { "text" => "new", "status" => "complete" })

      result = wait_for_latest_narration_complete!(scene: scene, timeout: 1)

      expect(result).to eq(latest)
      expect(result.payload["status"]).to eq("complete")
    end

    it "ignores older terminal rows when the latest is still streaming" do
      create(:event, scene: scene, kind: "narration",
             payload: { "text" => "old", "status" => "complete" })
      create(:event, scene: scene, kind: "narration",
             payload: { "text" => "new", "status" => "streaming" })

      expect {
        wait_for_latest_narration_complete!(scene: scene, timeout: 0.2)
      }.to raise_error(/last status="streaming"/)
    end

    it "raises with the last observed status when it times out" do
      create(:event, scene: scene, kind: "narration",
             payload: { "text" => "...", "status" => "streaming" })

      expect {
        wait_for_latest_narration_complete!(scene: scene, timeout: 0.2)
      }.to raise_error(/timed out after 0\.2s.*last status="streaming"/m)
    end

    it "raises with nil status when no narration event exists" do
      expect {
        wait_for_latest_narration_complete!(scene: scene, timeout: 0.2)
      }.to raise_error(/timed out after 0\.2s.*last status=nil/m)
    end

    it "polls multiple times and picks up a mid-flight transition to complete" do
      event = create(:event, scene: scene, kind: "narration",
                     payload: { "text" => "...", "status" => "streaming" })

      sleep_calls = 0
      allow(self).to receive(:sleep) do |_duration|
        sleep_calls += 1
        # Flip the row to complete on the third poll iteration.
        if sleep_calls == 3
          event.update!(payload: event.payload.merge("status" => "complete"))
        end
      end

      result = wait_for_latest_narration_complete!(scene: scene, timeout: 5)

      expect(result).to eq(event.reload)
      expect(result.payload["status"]).to eq("complete")
      expect(sleep_calls).to be >= 3
    end
  end
end
