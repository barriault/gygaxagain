module Admin
  module Factions
    class RowComponent < ViewComponent::Base
      def initialize(campaign:, faction:)
        @campaign = campaign
        @faction = faction
      end

      attr_reader :campaign, :faction
    end
  end
end
