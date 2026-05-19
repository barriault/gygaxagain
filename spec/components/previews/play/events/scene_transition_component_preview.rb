module Play
  module Events
    class SceneTransitionComponentPreview < ViewComponent::Preview
      def default
        scene  = Scene.first || Scene.new(campaign: Campaign.first)
        target = scene.campaign.scenes.where.not(id: scene.id).first
        event  = Event.new(
          scene: scene,
          kind: "scene_transition",
          payload: { "from_scene_id" => scene.id, "to_scene_id" => target&.id, "reason" => "narrator_marker" },
          occurred_at: Time.current
        )
        render Play::Events::SceneTransitionComponent.new(event: event)
      end
    end
  end
end
