import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Registers a custom Turbo Stream action `visit` so that broadcasts of the
// form `<turbo-stream action="visit" target="/some/path"></turbo-stream>`
// trigger a Turbo Drive navigation to the given path.
//
// Turbo 8 ships no built-in `visit` stream action, so without this
// registration the browser silently drops the broadcast. The play surface
// relies on this to auto-navigate when the server transitions the active
// scene (see Play::SceneTransitionService).
//
// The registration is global and idempotent: the first controller instance
// to connect installs the handler, subsequent connects are no-ops.
export default class extends Controller {
  connect() {
    if (typeof Turbo === "undefined" || !Turbo.StreamActions) return
    if (Turbo.StreamActions.visit) return

    Turbo.StreamActions.visit = function () {
      const target = this.getAttribute("target")
      if (target) Turbo.visit(target)
    }
  }
}
