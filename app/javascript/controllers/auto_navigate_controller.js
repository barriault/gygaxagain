import { Controller } from "@hotwired/stimulus"

// When a server-broadcast turbo-stream appends an element with
//   data-controller="auto-navigate" data-auto-navigate-url-value="/path"
// into the DOM, this controller mounts and immediately calls Turbo.visit
// on the given URL. Used by Play::SceneTransitionService to redirect the
// play surface to the incoming scene after a narrator-emitted transition.
//
// We use window.Turbo (which turbo-rails reassigns to the full module
// namespace at load time) rather than a named import, because the named
// import resolves to a frozen partial object that lacks .visit on some
// bundler configurations.
export default class extends Controller {
  static values = { url: String }

  connect() {
    const T = window.Turbo
    if (!T || !T.visit || !this.urlValue) return
    // Defer one tick so the rest of the turbo-stream batch finishes
    // applying before the navigation kicks in.
    requestAnimationFrame(() => T.visit(this.urlValue))
  }
}
