module Admin
  module Npcs
    class FormComponent < ViewComponent::Base
      def initialize(campaign:, npc:)
        @campaign = campaign
        @npc = npc
      end

      attr_reader :campaign, :npc

      def form_url
        if npc.persisted?
          helpers.admin_campaign_npc_path(campaign, npc)
        else
          helpers.admin_campaign_npcs_path(campaign)
        end
      end

      def form_method
        npc.persisted? ? :patch : :post
      end

      def submit_label
        npc.persisted? ? "Update NPC" : "Create NPC"
      end

      def header
        npc.persisted? ? "Edit NPC" : "New NPC"
      end
    end
  end
end
