module Narrator
  class AuditPromptBuilder
    def self.call(scene:, transition_event: nil)
      new(scene: scene, transition_event: transition_event).call
    end

    def initialize(scene:, transition_event: nil)
      @scene = scene
      @transition_event = transition_event
    end

    def call
      Narrator::Prompt.new(
        system: [ { type: "text", text: Narrator::AuditSystemPrompt.text } ],
        messages: [ { role: "user", content: scene_transcript } ],
        cache_breakpoints: [ 0 ],
        stop_sequences: nil
      )
    end

    private

    def scene_transcript
      events = scoped_events
      vm_events = events.map { Narrator::EventViewModel.new(_1) }
      header = "# Scene: #{@scene.title}\n\n#{@scene.summary}\n\n# Events (this visit)\n\n"
      header + vm_events.map { event_line(_1) }.join("\n\n")
    end

    def scoped_events
      return @scene.events.order(:occurred_at, :id) if @transition_event.nil?
      @scene.events_in_visit_ending_at(@transition_event)
    end

    def event_line(event_vm)
      "[#{event_vm.kind} @ #{event_vm.occurred_at_label}]\n#{event_vm.text}"
    end
  end
end
