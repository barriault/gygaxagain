module Admin
  class FactionSecretsController < Admin::ApplicationController
    before_action :load_campaign_and_faction
    before_action :load_secret, only: %i[show edit update destroy]

    def show
      render Admin::FactionSecrets::ShowComponent.new(campaign: @campaign, faction: @faction, secret: @secret)
    end

    def new
      @secret = @faction.secrets.new
      render Admin::FactionSecrets::FormComponent.new(campaign: @campaign, faction: @faction, secret: @secret)
    end

    def create
      @secret = @faction.secrets.new(faction_secret_params)
      if @secret.save
        redirect_to admin_campaign_faction_path(@campaign, @faction), notice: "Faction secret created."
      else
        render Admin::FactionSecrets::FormComponent.new(campaign: @campaign, faction: @faction, secret: @secret),
               status: :unprocessable_entity
      end
    end

    def edit
      render Admin::FactionSecrets::FormComponent.new(campaign: @campaign, faction: @faction, secret: @secret)
    end

    def update
      if @secret.update(faction_secret_params)
        redirect_to admin_campaign_faction_path(@campaign, @faction), notice: "Faction secret updated."
      else
        render Admin::FactionSecrets::FormComponent.new(campaign: @campaign, faction: @faction, secret: @secret),
               status: :unprocessable_entity
      end
    end

    def destroy
      @secret.destroy!
      redirect_to admin_campaign_faction_path(@campaign, @faction), notice: "Faction secret removed."
    end

    private

    def load_campaign_and_faction
      @campaign = current_user.campaigns.find(params[:campaign_id])
      @faction = @campaign.factions.find(params[:faction_id])
    rescue ActiveRecord::RecordNotFound
      head :not_found
    end

    def load_secret
      @secret = @faction.secrets.find(params[:id])
    end

    def faction_secret_params
      params.require(:faction_secret).permit(:label, :content)
    end
  end
end
