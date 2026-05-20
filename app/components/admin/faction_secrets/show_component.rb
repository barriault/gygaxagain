module Admin
  module FactionSecrets
    class ShowComponent < ViewComponent::Base
      def initialize(campaign:, faction:, secret:)
        @campaign = campaign
        @faction = faction
        @secret = secret
      end

      attr_reader :campaign, :faction, :secret
    end
  end
end
