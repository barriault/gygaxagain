module Admin
  module Npcs
    class IndexComponent < ViewComponent::Base
      def initialize(campaign:, npcs:)
        @campaign = campaign
        @npcs = npcs
      end

      attr_reader :campaign, :npcs
    end
  end
end
