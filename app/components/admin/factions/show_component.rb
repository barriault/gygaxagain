module Admin
  module Factions
    class ShowComponent < ViewComponent::Base
      def initialize(campaign:, faction:)
        @campaign = campaign
        @faction = faction
      end

      attr_reader :campaign, :faction

      def secrets
        @secrets ||= faction.secrets.order(:label)
      end
    end
  end
end
