require "rails_helper"

RSpec.describe "Cable configuration", type: :config do
  it "disables autotrim in production so TrimCableMessagesJob handles cleanup" do
    production_config = Rails.application.config_for(:cable, env: "production")
    expect(production_config[:autotrim]).to eq(false)
  end
end
