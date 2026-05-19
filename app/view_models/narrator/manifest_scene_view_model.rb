module Narrator
  # Player-facing snapshot of a scene used in the campaign-wide manifest
  # the narrator sees alongside the current scene's full briefing. This
  # view model intentionally exposes NO scene_secrets — non-current scenes'
  # hidden state is never in the narrator's prompt.
  class ManifestSceneViewModel < ApplicationViewModel
    expose :slug
    expose :title
    expose :summary
    expose :position
  end
end
