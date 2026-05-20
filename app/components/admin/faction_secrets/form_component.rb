module Admin
  module FactionSecrets
    class FormComponent < ViewComponent::Base
      def initialize(campaign:, faction:, secret:)
        @campaign = campaign
        @faction = faction
        @secret = secret
      end

      attr_reader :campaign, :faction, :secret

      def form_url
        if secret.persisted?
          helpers.admin_campaign_faction_faction_secret_path(campaign, faction, secret)
        else
          helpers.admin_campaign_faction_faction_secrets_path(campaign, faction)
        end
      end

      def form_method
        secret.persisted? ? :patch : :post
      end

      def heading
        secret.persisted? ? "Edit faction secret" : "New faction secret"
      end

      def submit_label
        secret.persisted? ? "Save" : "Create"
      end
    end
  end
end
