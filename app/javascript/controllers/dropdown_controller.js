import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  close(event) {
    const wasOpen = this.element.open
    this.element.open = false
    if (wasOpen && ["change", "keydown"].includes(event?.type)) {
      this.element.querySelector("summary").focus()
    }
  }

  dismiss(event) {
    if (!this.element.contains(event.target)) this.close()
  }
}
