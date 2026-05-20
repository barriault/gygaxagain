module Admin
  module Campaigns
    class HeaderComponent < ViewComponent::Base
      def initialize(campaign:)
        @campaign = campaign
      end

      attr_reader :campaign
    end
  end
end
