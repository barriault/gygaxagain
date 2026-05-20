module Admin
  module Npcs
    class ShowComponent < ViewComponent::Base
      def initialize(campaign:, npc:)
        @campaign = campaign
        @npc = npc
      end

      attr_reader :campaign, :npc

      def secrets
        @secrets ||= npc.secrets.order(:label)
      end
    end
  end
end
