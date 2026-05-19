module Play
  module Events
    class SceneTransitionComponent < ViewComponent::Base
      def initialize(event:)
        @event = event
      end

      attr_reader :event

      def label
        to_scene_id = event.payload["to_scene_id"]
        to_scene = event.scene.campaign.scenes.find_by(id: to_scene_id) if to_scene_id
        to_scene ? "→ #{to_scene.title}" : "(transition)"
      end

      def relative_time
        helpers.time_ago_in_words(event.occurred_at) + " ago"
      end
    end
  end
end
