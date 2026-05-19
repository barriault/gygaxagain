module Narrator
  # Builds the campaign-wide "geography" block injected into the narrator's
  # system prompt. Each entry is one scene's player-facing slug + title +
  # one-line spatial blurb. Secrets are NEVER included — non-current scenes
  # contribute only player-visible data to the prompt.
  class SceneManifest
    HEADER = <<~TXT.freeze
      # Campaign scenes (geography)

      Each entry is a known location in this campaign. You may transition the party
      to one of these by emitting `[[scene:<slug>]]` at the END of your response and
      stopping. Only emit a marker when the player has just declared movement to a
      matching location. See "Scene boundaries" in the system prompt for full rules.

    TXT

    def self.text_for(campaign)
      new(campaign).text
    end

    def initialize(campaign)
      @campaign = campaign
    end

    def text
      return HEADER + "(no scenes defined yet)" if scenes.empty?
      HEADER + scenes.map { |vm| line(vm) }.join("\n")
    end

    private

    attr_reader :campaign

    def scenes
      @scenes ||= campaign.scenes.order(:position).map { Narrator::ManifestSceneViewModel.new(_1) }
    end

    def line(vm)
      blurb = vm.summary.to_s.strip.presence || "(no summary)"
      "- `[[scene:#{vm.slug}]]` #{vm.title} — #{blurb}"
    end
  end
end
