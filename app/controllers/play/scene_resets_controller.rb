module Play
  # Alpha-only: clear the CURRENT VISIT's play history (events + LLM calls)
  # so the player can retry from a clean re-entry. Prior visits to this
  # scene are preserved.
  class SceneResetsController < ::ApplicationController
    def create
      Rails.logger.info("[SceneReset] ENTER scene_id=#{params[:scene_id]} user=#{current_user&.id}")
      scene = Scene.find(params[:scene_id])
      raise ActiveRecord::RecordNotFound unless current_user.campaigns.exists?(id: scene.campaign_id)

      started = scene.current_visit_started_at
      event_ids = scene.current_visit_events.pluck(:id)

      Event.transaction do
        Event.where(id: event_ids).destroy_all
        llm_scope = LlmCall.where(scene_id: scene.id)
        llm_scope = llm_scope.where("created_at > ?", started) if started
        llm_scope.delete_all
      end
      Rails.logger.info("[SceneReset] DELETED scene=#{scene.id} events=#{event_ids.size} (visit_started_at=#{started})")

      notice = started ? "This visit cleared. The scene will reframe on load." :
                         "Scene history cleared. The scene will reframe on load."
      redirect_to play_campaign_scene_url(scene.campaign, scene),
                  notice: notice, status: :see_other
    end
  end
end
