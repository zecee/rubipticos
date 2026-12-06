import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["letter", "answer"]

  connect() {
    this.sync()
  }

  input(event) {
    if (event.isComposing) return

    this.write(event.target, event.target.value)
  }

  paste(event) {
    event.preventDefault()
    this.write(event.target, event.clipboardData.getData("text"))
  }

  select(event) {
    event.target.select()
  }

  keydown(event) {
    if (event.isComposing) return

    const index = this.letterTargets.indexOf(event.target)
    if (event.key === "ArrowLeft" || event.key === "ArrowRight") {
      event.preventDefault()
      this.focus(index + (event.key === "ArrowLeft" ? -1 : 1))
    } else if (event.key === "Backspace" && !event.target.value && index > 0) {
      event.preventDefault()
      this.letterTargets[index - 1].value = ""
      this.focus(index - 1)
      this.sync()
    }
  }

  write(input, text) {
    const letters = text.normalize("NFC").toLocaleUpperCase("es").match(/\p{L}/gu) || []
    const index = this.letterTargets.indexOf(input)

    if (letters.length === 0) {
      input.value = ""
    } else {
      letters.slice(0, this.letterTargets.length - index).forEach((letter, offset) => {
        this.letterTargets[index + offset].value = letter
      })
      this.focus(Math.min(index + letters.length, this.letterTargets.length - 1))
    }
    this.sync()
  }

  focus(index) {
    const input = this.letterTargets[index]
    if (!input) return

    input.focus()
    input.select()
  }

  sync() {
    this.answerTarget.value = this.letterTargets.map(input => input.value).join("")
  }
}
