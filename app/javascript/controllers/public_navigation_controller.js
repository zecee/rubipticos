import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["panel", "toggle"]

  connect() {
    this.mobile = window.matchMedia("(max-width: 600px)")
    this.breakpointChanged = () => this.close()
    this.mobile.addEventListener("change", this.breakpointChanged)
    this.close()
    this.toggleTarget.hidden = false
    this.element.dataset.navigationReady = "true"
  }

  disconnect() {
    this.mobile.removeEventListener("change", this.breakpointChanged)
  }

  toggle() {
    const open = !this.element.classList.contains("navigation-open")
    this.setOpen(open)
    if (open) {
      this.panelTarget.querySelector("a")?.focus()
      this.refreshStreak()
    }
  }

  close(event) {
    const wasOpen = this.element.classList.contains("navigation-open")
    this.setOpen(false)
    if (wasOpen && event?.type === "keydown") this.toggleTarget.focus()
  }

  closeOnLink(event) {
    if (event.target.closest("a")) this.close()
  }

  dismiss(event) {
    if (!this.element.contains(event.target)) this.close()
  }

  refreshStreak() {
    if (!this.mobile.matches) return

    const frame = this.panelTarget.querySelector("turbo-frame#navigation-streak")
    if (!frame) return

    if (!frame.hasAttribute("src")) {
      frame.src = frame.dataset.src
    } else if (frame.hasAttribute("complete")) {
      frame.reload()
    }
  }

  setOpen(open) {
    this.element.classList.toggle("navigation-open", open)
    this.toggleTarget.setAttribute("aria-expanded", String(open))
    this.toggleTarget.setAttribute("aria-label", open ? "Cerrar menú" : "Abrir menú")
  }
}
