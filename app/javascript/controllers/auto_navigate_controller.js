import { Controller } from "@hotwired/stimulus"

// When a server-broadcast turbo-stream appends an element with
//   data-controller="auto-navigate" data-auto-navigate-url-value="/path"
// into the DOM, this controller mounts and immediately navigates the
// browser to the given URL. Used by Play::SceneTransitionService to
// redirect the play surface to the incoming scene after a narrator-
// emitted scene transition.
//
// Uses window.location.href (hard navigation) rather than Turbo.visit
// because a scene transition swaps in a different scene's secrets,
// roster behavior, and prompt context — a full page load is the right
// model. Hard navigation also avoids any Turbo Drive / Stimulus mount
// timing issues that could prevent a soft visit from firing.
export default class extends Controller {
  static values = { url: String }

  connect() {
    console.log("[auto-navigate] connected, url=", this.urlValue)
    if (!this.urlValue) {
      console.warn("[auto-navigate] no url, doing nothing")
      return
    }
    // Defer one tick so the rest of the turbo-stream batch finishes
    // applying before the navigation kicks in.
    requestAnimationFrame(() => {
      console.log("[auto-navigate] navigating to", this.urlValue)
      window.location.href = this.urlValue
    })
  }
}
