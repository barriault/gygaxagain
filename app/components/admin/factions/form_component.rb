module Admin
  module Factions
    class FormComponent < ViewComponent::Base
      def initialize(campaign:, faction:)
        @campaign = campaign
        @faction = faction
      end

      attr_reader :campaign, :faction

      def form_url
        if faction.persisted?
          helpers.admin_campaign_faction_path(campaign, faction)
        else
          helpers.admin_campaign_factions_path(campaign)
        end
      end

      def form_method
        faction.persisted? ? :patch : :post
      end

      def submit_label
        faction.persisted? ? "Update faction" : "Create faction"
      end

      def header
        faction.persisted? ? "Edit faction" : "New faction"
      end
    end
  end
end
