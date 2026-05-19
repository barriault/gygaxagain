module Narrator
  # Parses narrator output for [[scene:<slug>]] markers and resolves them
  # against the campaign's scenes. Returns the target Scene or nil.
  #
  # Rules:
  #   - Marker must appear in the final paragraph of the text (after the last
  #     "\n\n" break, or in a text with no breaks).
  #   - Slug must match Scene#slug scoped to the given campaign.
  #   - A marker pointing at the current scene (self-target) returns nil.
  class TransitionMarkerParser
    MARKER_RE = /\[\[scene:([a-z0-9-]+)\]\]/

    def self.parse(text, current_scene:, campaign:)
      new(text, current_scene: current_scene, campaign: campaign).parse
    end

    def initialize(text, current_scene:, campaign:)
      @text = text.to_s
      @current_scene = current_scene
      @campaign = campaign
    end

    def parse
      slug = extract_slug_from_final_paragraph
      return nil if slug.nil?
      target = campaign.scenes.find_by(slug: slug)
      return nil if target.nil?
      return nil if target.id == current_scene.id
      target
    end

    private

    attr_reader :text, :current_scene, :campaign

    def extract_slug_from_final_paragraph
      final = text.split(/\n\n+/).last.to_s
      m = final.match(MARKER_RE)
      m && m[1]
    end
  end
end
