import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["button", "icon"]

  connect() {
    this.systemTheme = window.matchMedia("(prefers-color-scheme: dark)")
    this.systemChanged = () => this.restore()
    this.systemTheme.addEventListener("change", this.systemChanged)
    this.restore()
    this.buttonTarget.hidden = false
  }

  disconnect() {
    this.systemTheme.removeEventListener("change", this.systemChanged)
  }

  toggle() {
    const theme = document.documentElement.dataset.theme === "dark" ? "light" : "dark"
    try {
      window.localStorage.setItem("rubipticos-theme", theme)
    } catch {
      // Changing the current page's theme does not require persistent storage.
    }
    this.apply(theme)
  }

  restore() {
    let preference
    try {
      preference = window.localStorage.getItem("rubipticos-theme")
    } catch {
      // Fall back to the system theme if browser storage is unavailable.
    }
    this.apply(preference === "light" || preference === "dark" ? preference :
      (this.systemTheme.matches ? "dark" : "light"))
  }

  apply(theme) {
    const dark = theme === "dark"
    document.documentElement.dataset.theme = theme
    document.querySelector('meta[name="theme-color"]').content = dark ? "#19181c" : "#faf8f3"
    this.buttonTarget.setAttribute("aria-pressed", String(dark))
    this.buttonTarget.title = dark ? "Activar modo claro" : "Activar modo oscuro"
    this.iconTarget.textContent = dark ? "☀" : "☾"
  }
}
