import { Controller } from "@hotwired/stimulus"

// Connects to data-controller="overflow-menu"
//
// Targets:
//   - button : the trigger button; receives aria-expanded sync
//   - panel  : the dropdown panel; carries data-open="true|false"
//
// Behaviors:
//   - toggle()  — flip open state; stopPropagation so the document-click
//                 listener doesn't immediately re-close after opening.
//   - close()   — set closed
//   - outside-click closes (anywhere outside the controller root)
//   - Escape closes
export default class extends Controller {
  static targets = ["button", "panel"]

  connect() {
    this.setOpen(false)
    this._onDocClick = this.handleDocClick.bind(this)
    this._onKeydown = this.handleKeydown.bind(this)
    document.addEventListener("click", this._onDocClick)
    document.addEventListener("keydown", this._onKeydown)
  }

  disconnect() {
    document.removeEventListener("click", this._onDocClick)
    document.removeEventListener("keydown", this._onKeydown)
  }

  toggle(event) {
    if (event) event.stopPropagation()
    this.setOpen(!this.isOpen())
  }

  close() {
    this.setOpen(false)
  }

  handleDocClick(event) {
    if (!this.isOpen()) return
    if (this.element.contains(event.target)) return
    this.close()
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
    if (this.hasButtonTarget) this.buttonTarget.setAttribute("aria-expanded", v)
  }
}
