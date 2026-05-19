# Be sure to restart your server when you modify this file.

# Version of your assets, change this if you want to expire all your assets.
Rails.application.config.assets.version = "1.0"

# Add additional assets to the asset load path.
# Rails.application.config.assets.paths << Emoji.images_path

# In development, blow away any leftover precompiled assets in
# public/assets/. Propshaft's `Assembly#resolver` picks the *static* resolver
# whenever public/assets/.manifest.json exists (see propshaft/assembly.rb),
# which serves the on-disk fingerprinted bundles and IGNORES the live build
# in app/assets/builds/. That means a stray `bin/rails assets:precompile`
# (or a leftover from another branch) silently shadows every JS/CSS change
# until the user manually clears public/assets/ — including new Stimulus
# controllers, which the page reports as "controller never connected"
# with no console error, because the served bundle simply doesn't register
# them. Deleting the directory on dev boot forces Propshaft into the
# dynamic resolver and keeps live builds authoritative.
if Rails.env.development? && (assets_dir = Rails.root.join("public/assets")).exist?
  warn "[assets] Removing stale public/assets/ so Propshaft serves live builds " \
       "from app/assets/builds/ (was: #{assets_dir})"
  FileUtils.rm_rf(assets_dir)
end
