module Play
  # Orchestrates a narrator-emitted scene transition. Called from
  # NarrationJob after the LLM finishes streaming, when the post-
  # processor finds a valid [[scene:<slug>]] marker in the output.
  class SceneTransitionService
    def self.perform(narration_event:, target_scene:)
      new(narration_event:, target_scene:).perform
    end

    def initialize(narration_event:, target_scene:)
      @narration_event = narration_event
      @target_scene = target_scene
    end

    def perform
      transition = create_transition_event
      enqueue_audit(transition)
      broadcast_redirect
      transition
    end

    private

    attr_reader :narration_event, :target_scene

    def outgoing_scene = narration_event.scene
    def campaign       = outgoing_scene.campaign

    def create_transition_event
      Event.create!(
        scene: outgoing_scene,
        kind: "scene_transition",
        turn_number: narration_event.turn_number,
        payload: {
          "from_scene_id"      => outgoing_scene.id,
          "to_scene_id"        => target_scene.id,
          "reason"             => "narrator_marker",
          "narration_event_id" => narration_event.id
        }
      )
    end

    def enqueue_audit(transition)
      SceneAuditJob.perform_later(scene_transition_event_id: transition.id)
    end

    def broadcast_redirect
      url = Rails.application.routes.url_helpers
                 .play_campaign_scene_path(campaign, target_scene)
      Turbo::StreamsChannel.broadcast_action_to(
        [ outgoing_scene, campaign.user ],
        action: :visit,
        target: url
      )
    end
  end
end
