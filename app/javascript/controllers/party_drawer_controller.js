import { Controller } from "@hotwired/stimulus"

// Connects to data-controller="party-drawer"
//
// Targets:
//   - panel    : the <aside> that slides in
//   - backdrop : the dimmed overlay behind the panel
//
// State is carried by data-open="true|false" on both targets. CSS keys off
// data-open via Tailwind's data-[open=true]: variants — no class-list mutation.
//
// Closes on Escape, on backdrop click (wired in the markup via data-action),
// and on Turbo navigation (controller disconnect resets state on the next mount).
export default class extends Controller {
  static targets = ["panel", "backdrop"]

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

  open() {
    this.setOpen(true)
    if (this.hasPanelTarget) this.panelTarget.focus()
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
    const v = value ? "true" : "false"
    if (this.hasPanelTarget) this.panelTarget.dataset.open = v
    if (this.hasBackdropTarget) this.backdropTarget.dataset.open = v
    const toggle = this.element.querySelector('[data-action~="party-drawer#toggle"]')
    if (toggle) toggle.setAttribute("aria-expanded", v)
  }
}
