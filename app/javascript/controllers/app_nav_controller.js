import { Controller } from "@hotwired/stimulus"

// Connects to data-controller="app-nav"
//
// Targets:
//   - panel : the collapsed mobile panel that holds Admin + Sign out
//
// Toggles data-open on the panel. Closes on Escape.
export default class extends Controller {
  static targets = ["panel"]

  connect() {
    this.setOpen(false)
    this._onKeydown = this.handleKeydown.bind(this)
    document.addEventListener("keydown", this._onKeydown)
  }

  disconnect() {
    document.removeEventListener("keydown", this._onKeydown)
  }

  toggle() {
    this.setOpen(!this.isOpen())
  }

  close() {
    this.setOpen(false)
  }

  handleKeydown(event) {
    if (event.key === "Escape" && this.isOpen()) {
      event.preventDefault()
      this.close()
    }
  }

  isOpen() {
    return this.hasPanelTarget && this.panelTarget.dataset.open === "true"
  }

  setOpen(value) {
    if (!this.hasPanelTarget) return
    const v = value ? "true" : "false"
    this.panelTarget.dataset.open = v
    const toggle = this.element.querySelector('[data-action~="app-nav#toggle"]')
    if (toggle) toggle.setAttribute("aria-expanded", v)
  }
}
