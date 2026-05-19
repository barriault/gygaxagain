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

    # Stale framing-streaming events block re-firing. If a NarrationJob died
    # mid-stream, its narration event sits at status: "streaming" forever; the
    # `events.empty?` guard would never re-fire framing because the event still
    # exists. Treat a lone, never-completed framing narration that's older than
    # this window as failed and re-fire from scratch.
    STALE_FRAMING_AFTER = 30.seconds

    def framing_trigger
      clear_stale_framing_streaming
      return "framing"          if @scene.events.empty?
      return "revisit_framing"  if arriving_via_transition?
      nil
    end

    # If the scene has exactly one event and it's a framing narration that
    # never finished streaming, destroy it so the caller falls through to the
    # `events.empty?` branch and re-fires framing. Conservative on purpose: we
    # only act when the scene contains *only* a stale framing — anything richer
    # (e.g. PC declarations, dice rolls, completed narrations) means the scene
    # already has real history and a stale streaming event is somebody else's
    # problem to surface (UI shows "errored", admin can investigate).
    def clear_stale_framing_streaming
      events = @scene.events.to_a
      return unless events.size == 1
      ev = events.first
      return unless ev.kind == "narration"
      return unless ev.payload["status"] == "streaming"
      return unless ev.payload["trigger"] == "framing"
      return unless ev.created_at < STALE_FRAMING_AFTER.ago

      Rails.logger.warn("[ScenesController] destroying stale framing narration " \
                        "scene_id=#{@scene.id} event_id=#{ev.id} " \
                        "age=#{(Time.current - ev.created_at).to_i}s")
      ev.destroy!
      # The events association may still cache the destroyed row; reload so
      # the subsequent `@scene.events.empty?` check sees fresh state.
      @scene.events.reload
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
