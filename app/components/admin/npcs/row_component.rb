module Admin
  module Npcs
    class RowComponent < ViewComponent::Base
      def initialize(campaign:, npc:)
        @campaign = campaign
        @npc = npc
      end

      attr_reader :campaign, :npc
    end
  end
end
