require "rails_helper"

RSpec.describe "Recurring jobs configuration", type: :config do
  let(:production_recurring) do
    ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/recurring.yml"))["production"]
  end

  describe "trim_cable_messages" do
    let(:entry) { production_recurring["trim_cable_messages"] }

    it "is present so Solid Cable messages get cleaned up after autotrim is disabled" do
      expect(entry).to be_a(Hash)
    end

    it "invokes TrimCableMessagesJob" do
      expect(entry["class"]).to eq("TrimCableMessagesJob")
    end

    it "runs hourly on a different minute from clear_solid_queue_finished_jobs" do
      expect(entry["schedule"]).to match(/every hour/)
      sq_clear = production_recurring["clear_solid_queue_finished_jobs"]
      expect(entry["schedule"]).not_to eq(sq_clear["schedule"])
    end
  end
end
