module Admin
  module NpcSecrets
    class FormComponent < ViewComponent::Base
      def initialize(campaign:, npc:, secret:)
        @campaign = campaign
        @npc = npc
        @secret = secret
      end

      attr_reader :campaign, :npc, :secret

      def form_url
        if secret.persisted?
          helpers.admin_campaign_npc_npc_secret_path(campaign, npc, secret)
        else
          helpers.admin_campaign_npc_npc_secrets_path(campaign, npc)
        end
      end

      def form_method
        secret.persisted? ? :patch : :post
      end

      def heading
        secret.persisted? ? "Edit NPC secret" : "New NPC secret"
      end

      def submit_label
        secret.persisted? ? "Save" : "Create"
      end
    end
  end
end
