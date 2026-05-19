module Play
  class ScenesController < ::ApplicationController
    def play
      @scene = current_user.campaigns.find(params[:campaign_id]).scenes.find(params[:id])
      fire_framing_if_needed unless prefetch_request?
      render Play::Scenes::PlayComponent.new(scene: @scene)
    end

    private

    def fire_framing_if_needed
      trigger = framing_trigger
      return if trigger.nil?

      narration = @scene.events.create!(
        kind: "narration",
        turn_number: next_turn_number,
        payload: { "text" => "", "status" => "streaming", "trigger" => trigger }
      )
      NarrationJob.perform_later(scene_id: @scene.id, narration_event_id: narration.id, trigger: trigger)
    end

    def framing_trigger
      return "framing"          if @scene.events.empty?
      return "revisit_framing"  if arriving_via_transition?
      nil
    end

    def arriving_via_transition?
      last = Event.joins(:scene)
                  .where(scenes: { campaign_id: @scene.campaign_id })
                  .order(occurred_at: :desc, id: :desc).first
      last&.kind == "scene_transition" &&
        last.payload["to_scene_id"] == @scene.id
    end

    def next_turn_number
      return 0 if @scene.events.empty?
      @scene.events.maximum(:turn_number).to_i + 1
    end

    # Turbo Drive 8 prefetches links on hover. We don't want hover to fire a
    # framing LLM call. Browsers send Sec-Purpose: prefetch (current spec) or
    # the older Purpose: prefetch header.
    def prefetch_request?
      request.headers["Sec-Purpose"]&.include?("prefetch") ||
        request.headers["Purpose"] == "prefetch" ||
        request.headers["X-Sec-Purpose"] == "prefetch"
    end
  end
end
