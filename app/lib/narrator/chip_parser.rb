module Narrator
  class ChipParser
    CHIP_RE      = /\[\[(?<expr>\S+)\s*(?:—|--|-)\s*(?<pc>[A-Za-z]+)\s+(?<reason>[^\]]+?)\]\]/
    OPEN_CHIP_RE = /\[\[(?<expr>\S*)\s*(?:—|--|-)?\s*(?<pc>[A-Za-z]*)?\s*(?<reason>[^\]]*?)\z/
    # Scene-transition markers ([[scene:<slug>]]) look like open chips to the
    # OPEN_CHIP_RE pattern, which would otherwise leave the composer stuck on
    # "Roll the dice above to continue." after a transition. Strip them before
    # applying the chip regexes — this affects chip detection only, not the
    # text rendered to the player.
    SCENE_MARKER_RE = /\[\[scene:[a-z0-9-]+\]\]/

    Result = Data.define(:chips, :open_chip) do
      def open_chip? = !open_chip.nil?
    end

    def self.parse(text)
      str = text.to_s.gsub(SCENE_MARKER_RE, "")
      chips = str.scan(CHIP_RE).map do |expr, pc, reason|
        { full: "[[#{expr} — #{pc} #{reason}]]", expression: expr, pc_name: pc, reason: reason.strip }
      end

      stripped = str.gsub(CHIP_RE, "")
      open = nil
      if (m = stripped.match(OPEN_CHIP_RE)) && m[:expr].to_s.length.positive?
        open = { expression: m[:expr], pc_name: m[:pc].to_s, reason: m[:reason].to_s.strip }
      end

      Result.new(chips: chips, open_chip: open)
    end
  end
end
