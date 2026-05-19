module Play
  class CampaignsController < ::ApplicationController
    def index
      @campaigns = current_user.campaigns.order(:name)
      render Play::Campaigns::PickerComponent.new(campaigns: @campaigns)
    end

    def play
      @campaign = current_user.campaigns.find(params[:id])
      current_user.update_column(:last_played_campaign_id, @campaign.id)

      target = resume_scene
      if target
        redirect_to play_campaign_scene_path(@campaign, target)
      else
        render Play::Campaigns::PlaceholderComponent.new(campaign: @campaign)
      end
    end

    private

    def resume_scene
      last_transition = Event.joins(:scene)
                             .where(scenes: { campaign_id: @campaign.id })
                             .where(kind: "scene_transition")
                             .order(occurred_at: :desc, id: :desc).first
      if last_transition
        target_id = last_transition.payload["to_scene_id"]
        scene = @campaign.scenes.find_by(id: target_id)
        return scene if scene
      end
      @campaign.start_scene
    end
  end
end
