module Admin
  module Factions
    class IndexComponent < ViewComponent::Base
      def initialize(campaign:, factions:)
        @campaign = campaign
        @factions = factions
      end

      attr_reader :campaign, :factions
    end
  end
end
