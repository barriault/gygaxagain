module Admin
  class NpcSecretsController < Admin::ApplicationController
    before_action :load_campaign_and_npc
    before_action :load_secret, only: %i[show edit update destroy]

    def show
      render Admin::NpcSecrets::ShowComponent.new(campaign: @campaign, npc: @npc, secret: @secret)
    end

    def new
      @secret = @npc.secrets.new
      render Admin::NpcSecrets::FormComponent.new(campaign: @campaign, npc: @npc, secret: @secret)
    end

    def create
      @secret = @npc.secrets.new(npc_secret_params)
      if @secret.save
        redirect_to admin_campaign_npc_path(@campaign, @npc), notice: "NPC secret created."
      else
        render Admin::NpcSecrets::FormComponent.new(campaign: @campaign, npc: @npc, secret: @secret),
               status: :unprocessable_entity
      end
    end

    def edit
      render Admin::NpcSecrets::FormComponent.new(campaign: @campaign, npc: @npc, secret: @secret)
    end

    def update
      if @secret.update(npc_secret_params)
        redirect_to admin_campaign_npc_path(@campaign, @npc), notice: "NPC secret updated."
      else
        render Admin::NpcSecrets::FormComponent.new(campaign: @campaign, npc: @npc, secret: @secret),
               status: :unprocessable_entity
      end
    end

    def destroy
      @secret.destroy!
      redirect_to admin_campaign_npc_path(@campaign, @npc), notice: "NPC secret removed."
    end

    private

    def load_campaign_and_npc
      @campaign = current_user.campaigns.find(params[:campaign_id])
      @npc = @campaign.npcs.find(params[:npc_id])
    rescue ActiveRecord::RecordNotFound
      head :not_found
    end

    def load_secret
      @secret = @npc.secrets.find(params[:id])
    end

    def npc_secret_params
      params.require(:npc_secret).permit(:label, :content)
    end
  end
end
