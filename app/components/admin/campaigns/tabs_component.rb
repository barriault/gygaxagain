module Admin
  module Campaigns
    class TabsComponent < ViewComponent::Base
      TABS = [
        { key: :scenes,             label: "Scenes",   path_helper: :admin_campaign_scenes_path,             count_method: :scenes },
        { key: :factions,           label: "Factions", path_helper: :admin_campaign_factions_path,           count_method: :factions },
        { key: :npcs,               label: "NPCs",     path_helper: :admin_campaign_npcs_path,               count_method: :npcs },
        { key: :player_characters,  label: "PCs",      path_helper: :admin_campaign_player_characters_path,  count_method: :player_characters }
      ].freeze

      def initialize(campaign:, active:)
        @campaign = campaign
        @active = active
      end

      attr_reader :campaign, :active

      def tabs
        TABS.map do |t|
          {
            key: t[:key],
            label: t[:label],
            href: helpers.send(t[:path_helper], campaign),
            count: campaign.public_send(t[:count_method]).count,
            active?: t[:key] == active
          }
        end
      end
    end
  end
end
