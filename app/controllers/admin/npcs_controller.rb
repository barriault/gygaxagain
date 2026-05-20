module Admin
  class NpcsController < Admin::ApplicationController
    before_action :load_campaign
    before_action :load_npc, only: [ :show, :edit, :update, :destroy ]

    def index
      npcs = @campaign.npcs.order(:name)
      render Admin::Npcs::IndexComponent.new(campaign: @campaign, npcs: npcs)
    end

    def show
      render Admin::Npcs::ShowComponent.new(campaign: @campaign, npc: @npc)
    end

    def new
      @npc = @campaign.npcs.build
      render Admin::Npcs::FormComponent.new(campaign: @campaign, npc: @npc)
    end

    def create
      @npc = @campaign.npcs.build(npc_params)
      if @npc.save
        redirect_to admin_campaign_npc_path(@campaign, @npc), notice: "NPC created."
      else
        render Admin::Npcs::FormComponent.new(campaign: @campaign, npc: @npc),
               status: :unprocessable_entity
      end
    end

    def edit
      render Admin::Npcs::FormComponent.new(campaign: @campaign, npc: @npc)
    end

    def update
      if @npc.update(npc_params)
        redirect_to admin_campaign_npc_path(@campaign, @npc), notice: "NPC updated."
      else
        render Admin::Npcs::FormComponent.new(campaign: @campaign, npc: @npc),
               status: :unprocessable_entity
      end
    end

    def destroy
      @npc.destroy
      redirect_to admin_campaign_npcs_path(@campaign), notice: "NPC deleted."
    end

    private

    def load_campaign
      @campaign = current_user.campaigns.find(params[:campaign_id])
    end

    def load_npc
      @npc = @campaign.npcs.find(params[:id])
    end

    def npc_params
      params.require(:npc).permit(:name, :public_description, :location)
    end
  end
end
