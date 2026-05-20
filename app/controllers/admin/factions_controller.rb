module Admin
  class FactionsController < Admin::ApplicationController
    before_action :load_campaign
    before_action :load_faction, only: [ :show, :edit, :update, :destroy ]

    def index
      factions = @campaign.factions.order(:name)
      render Admin::Factions::IndexComponent.new(campaign: @campaign, factions: factions)
    end

    def show
      render Admin::Factions::ShowComponent.new(campaign: @campaign, faction: @faction)
    end

    def new
      @faction = @campaign.factions.build
      render Admin::Factions::FormComponent.new(campaign: @campaign, faction: @faction)
    end

    def create
      @faction = @campaign.factions.build(faction_params)
      if @faction.save
        redirect_to admin_campaign_faction_path(@campaign, @faction), notice: "Faction created."
      else
        render Admin::Factions::FormComponent.new(campaign: @campaign, faction: @faction),
               status: :unprocessable_entity
      end
    end

    def edit
      render Admin::Factions::FormComponent.new(campaign: @campaign, faction: @faction)
    end

    def update
      if @faction.update(faction_params)
        redirect_to admin_campaign_faction_path(@campaign, @faction), notice: "Faction updated."
      else
        render Admin::Factions::FormComponent.new(campaign: @campaign, faction: @faction),
               status: :unprocessable_entity
      end
    end

    def destroy
      @faction.destroy
      redirect_to admin_campaign_factions_path(@campaign), notice: "Faction deleted."
    end

    private

    def load_campaign
      @campaign = current_user.campaigns.find(params[:campaign_id])
    end

    def load_faction
      @faction = @campaign.factions.find(params[:id])
    end

    def faction_params
      params.require(:faction).permit(:name, :public_description)
    end
  end
end
