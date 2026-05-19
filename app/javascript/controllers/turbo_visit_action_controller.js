import { Controller } from "@hotwired/stimulus"

// Registers a custom Turbo Stream action `visit` so broadcasts of
//   <turbo-stream action="visit" target="/some/path"></turbo-stream>
// trigger a Turbo Drive navigation to the given path. Turbo 8 ships no
// built-in `visit` action so without this registration the browser
// silently drops the broadcast. The play surface relies on this to
// auto-navigate when the server transitions the active scene (see
// Play::SceneTransitionService).
//
// Uses window.Turbo (not a named import) because turbo-rails re-assigns
// window.Turbo to the full module namespace at load time; a named import
// can resolve to a frozen partial object that lacks StreamActions, in
// which case the guard would early-return and the action would never
// register.
//
// The registration is global and idempotent: the first controller
// instance to connect installs the handler, subsequent connects are
// no-ops.
export default class extends Controller {
  connect() {
    const T = window.Turbo
    if (!T || !T.StreamActions) {
      console.warn("[turbo-visit-action] Turbo or StreamActions not available")
      return
    }
    if (T.StreamActions.visit) return

    T.StreamActions.visit = function () {
      const target = this.getAttribute("target")
      if (target) T.visit(target)
    }
  }
}
