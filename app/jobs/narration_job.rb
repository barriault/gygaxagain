class NarrationJob < ApplicationJob
  queue_as :narration

  discard_on ActiveRecord::RecordNotFound, KeyError, Llm::ConfigError

  FLUSH_MS    = 80
  FLUSH_BYTES = 25

  def perform(scene_id:, narration_event_id:, trigger:)
    scene    = Scene.find(scene_id)
    event    = scene.events.find(narration_event_id)
    campaign = scene.campaign
    user     = campaign.user

    prompt = build_prompt(scene:, trigger:)

    accumulator = +""
    buffer      = +""
    last_flush  = monotonic_ms

    llm_call = Llm::Call.execute_streaming(
      purpose: :narration,
      user: user, campaign: campaign, scene: scene,
      **prompt.to_call_kwargs
    ) do |text:|
      accumulator << text
      buffer      << text
      now = monotonic_ms
      if now - last_flush >= FLUSH_MS || buffer.bytesize >= FLUSH_BYTES
        flush(event, accumulator, status: "streaming")
        buffer.clear
        last_flush = now
      end
    end

    if llm_call.successful?
      finalize_success(event, accumulator, llm_call)
    else
      finalize_error(event, accumulator, llm_call)
    end
  rescue StandardError => e
    # Mark the event errored so the user sees a clear "failed" state instead
    # of perma-streaming. Re-raise so ActiveJob can still apply retry/discard.
    if defined?(event) && event
      error_message = "#{e.class.name}: #{e.message}".byteslice(0, 500)
      text          = defined?(accumulator) ? accumulator.to_s : ""
      event.with_lock do
        event.update!(payload: event.payload.merge(
          "text" => text, "status" => "errored", "error_message" => error_message
        ))
      end
      broadcast_replace(event)
    end
    Rails.logger.error("[NarrationJob] #{e.class}: #{e.message}\n#{e.backtrace.first(10).join("\n")}")
    raise
  end

  private

  def build_prompt(scene:, trigger:)
    case trigger.to_s
    when "framing"
      Narrator::PromptBuilder.framing(scene: scene)
    when "revisit_framing"
      Narrator::PromptBuilder.revisit_framing(scene: scene)
    when "resolution"
      decls = scene.events
                   .where(kind: "pc_declaration",
                          turn_number: Player::SceneStateViewModel.new(scene).current_turn_number)
                   .order(:occurred_at, :id)
                   .map { |e| { pc: e.pc, text: e.payload["text"] } }
      Narrator::PromptBuilder.resolution(scene: scene, current_turn_declarations: decls)
    when "continuation"
      latest_roll = scene.events.where(kind: "dice_roll").order(:occurred_at, :id).last
      Narrator::PromptBuilder.continuation(scene: scene, latest_roll: latest_roll)
    else
      raise KeyError, "Unknown trigger: #{trigger}"
    end
  end

  def flush(event, text, status:)
    event.with_lock do
      event.update!(payload: event.payload.merge("text" => text, "status" => status))
    end
    broadcast_replace(event)
  end

  def finalize_success(event, text, llm_call)
    final_text = text + matched_stop_sequence(llm_call).to_s
    event.with_lock do
      event.update!(payload: event.payload.merge(
        "text" => final_text, "status" => "complete", "llm_call_id" => llm_call.id
      ))
    end
    broadcast_replace(event)
    Player::ChromeBroadcaster.refresh(event.scene)
    process_transition_marker(event, final_text)
  end

  def process_transition_marker(event, final_text)
    target = Narrator::TransitionMarkerParser.parse(
      final_text,
      current_scene: event.scene,
      campaign: event.scene.campaign
    )
    return if target.nil?
    Play::SceneTransitionService.perform(narration_event: event, target_scene: target)
    strip_marker_from_event_text(event)
    # Re-fire the chrome refresh AFTER the marker has been stripped from the
    # persisted event text. The first refresh in finalize_success ran while the
    # narration text still contained [[scene:<slug>]], which Player::
    # SceneStateViewModel's OPEN_CHIP_RE matches, pushing the phase to
    # :awaiting_roll and leaving the composer stuck on "Roll the dice above to
    # continue." This second broadcast re-derives the phase from the cleaned
    # text, which puts the composer back to its idle "What's next?" state
    # while the player's browser navigates to the new scene.
    Player::ChromeBroadcaster.refresh(event.scene)
  rescue StandardError => e
    # A failure in transition handling must not retry the narration. Log and
    # leave the player on the current scene; admin can intervene if needed.
    Rails.logger.error("[NarrationJob] transition post-process failed: #{e.class}: #{e.message}")
  end

  # After a successful transition, remove the raw [[scene:<slug>]] marker from
  # the narration event's persisted text so the player doesn't see the marker
  # syntax in the rendered log. Strip the matched marker plus any trailing
  # whitespace, then re-broadcast the replace so the open log updates in place.
  def strip_marker_from_event_text(event)
    changed = false
    event.with_lock do
      text = event.payload["text"].to_s
      cleaned = text.gsub(Narrator::TransitionMarkerParser::MARKER_RE, "").rstrip
      if cleaned != text
        event.update!(payload: event.payload.merge("text" => cleaned))
        changed = true
      end
    end
    broadcast_replace(event) if changed
  end

  # Anthropic strips the matched stop sequence from the streamed text. Re-append
  # it so dice chips ("[[…]]") arrive intact for ChipParser to render as buttons.
  def matched_stop_sequence(llm_call)
    return nil unless llm_call.response_payload["stop_reason"] == "stop_sequence"
    llm_call.response_payload["stop_sequence"]
  end

  def finalize_error(event, text, llm_call)
    event.with_lock do
      event.update!(payload: event.payload.merge(
        "text" => text, "status" => "errored",
        "llm_call_id" => llm_call.id,
        "error_message" => llm_call.error_message
      ))
    end
    broadcast_replace(event)
    Player::ChromeBroadcaster.refresh(event.scene)
  end

  def broadcast_replace(event)
    scene = event.scene
    user  = scene.campaign.user

    Turbo::StreamsChannel.broadcast_replace_to(
      [ scene, user ],
      target:     ActionView::RecordIdentifier.dom_id(event),
      renderable: Play::Events::NarrationComponent.new(event: event),
      layout:     false
    )
  end

  def monotonic_ms
    (Process.clock_gettime(Process::CLOCK_MONOTONIC) * 1000).to_i
  end
end
