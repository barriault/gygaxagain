module Play
  module Scenes
    class InputDockComponentPreview < ViewComponent::Preview
      def default
        campaign = Campaign.new(name: "Preview Campaign")
        scene = Scene.new(id: 1, title: "Preview Scene", campaign: campaign)
        render Play::Scenes::InputDockComponent.new(scene: scene)
      end
    end
  end
end
