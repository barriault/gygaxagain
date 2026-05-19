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

    # Trigger the player's browser to navigate to the incoming scene URL.
    #
    # Previous attempt registered a custom Turbo.StreamActions.visit handler
    # via a Stimulus controller on the play wrapper, but that registration
    # was unreliable in production (Stimulus connect / bundle timing). The
    # current approach is deterministic Stimulus-mount: we append a tiny
    # <div data-controller="auto-navigate" data-auto-navigate-url-value=...>
    # into a hidden sink on the play surface. The Stimulus runtime mounts
    # the auto-navigate controller as soon as the element appears in the
    # DOM, and the controller calls Turbo.visit on the target URL.
    def broadcast_redirect
      url = Rails.application.routes.url_helpers
                 .play_campaign_scene_path(campaign, target_scene)
      sink_id = ActionView::RecordIdentifier.dom_id(outgoing_scene, :auto_navigate_sink)
      html = ApplicationController.helpers.tag.div(
        "",
        data: {
          controller: "auto-navigate",
          auto_navigate_url_value: url
        }
      )
      Turbo::StreamsChannel.broadcast_append_to(
        [ outgoing_scene, campaign.user ],
        target: sink_id,
        html: html
      )
    end
  end
end
