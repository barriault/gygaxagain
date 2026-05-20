module Admin
  module Scenes
    class IndexComponent < ViewComponent::Base
      def initialize(campaign:, scenes:)
        @campaign = campaign
        @scenes = scenes
      end

      attr_reader :campaign, :scenes
    end
  end
end
