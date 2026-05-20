module Admin
  module NpcSecrets
    class ShowComponent < ViewComponent::Base
      def initialize(campaign:, npc:, secret:)
        @campaign = campaign
        @npc = npc
        @secret = secret
      end

      attr_reader :campaign, :npc, :secret
    end
  end
end
