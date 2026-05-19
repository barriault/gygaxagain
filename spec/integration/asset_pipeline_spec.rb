require "rails_helper"

# Propshaft's Assembly#resolver picks the STATIC resolver as soon as
# public/assets/.manifest.json exists, and serves the on-disk fingerprinted
# bundles from public/assets/ — completely ignoring the live build in
# app/assets/builds/. That can silently shadow every JS/CSS change in
# development until somebody manually clears public/assets/, which is a
# brutal failure mode for newly added Stimulus controllers: they appear
# registered in source, the built bundle on disk has them, but the served
# bundle is the stale precompile and the controllers never mount.
#
# config/initializers/assets.rb removes public/assets/ at boot in
# development so Propshaft falls through to the dynamic resolver. These
# specs verify the contract that protects against the regression.
RSpec.describe "Asset pipeline guards", type: :request do
  it "registers every Stimulus controller file in app/javascript/application.js" do
    application_js   = Rails.root.join("app/javascript/application.js").read
    controller_files = Dir[Rails.root.join("app/javascript/controllers/*_controller.js")]

    missing = controller_files.each_with_object([]) do |path, acc|
      basename       = File.basename(path, "_controller.js")
      stimulus_name  = basename.tr("_", "-")
      registration   = %{application.register("#{stimulus_name}"}
      acc << stimulus_name unless application_js.include?(registration)
    end

    expect(missing).to be_empty,
      "Stimulus controllers present in app/javascript/controllers/ but not " \
      "registered in app/javascript/application.js: #{missing.inspect}. " \
      "An unregistered controller never mounts in the browser — add an " \
      "application.register call for each."
  end

  it "leaves no stale public/assets/ directory in development" do
    # The initializer at config/initializers/assets.rb is the enforcement
    # point. By the time RSpec boots, the initializer has already run.
    skip "Only meaningful in development" unless Rails.env.development?
    expect(Rails.root.join("public/assets")).not_to exist
  end
end
