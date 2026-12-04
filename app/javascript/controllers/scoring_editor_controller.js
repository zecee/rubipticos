import { Controller } from "@hotwired/stimulus"

// Pantalla de Puntajes del admin. Mientras se edita:
// - recalcula la base (puntos × multiplicador) de cada tipo en cada dificultad,
// - marca las tarjetas con cambios sin guardar o con valores fuera de rango,
// - cuenta los cambios en la barra de guardado y permite descartarlos,
// - suma o resta con los botones − y + sin salirse del mínimo y el máximo.
// Sin JavaScript el formulario funciona igual: solo faltan estas ayudas.
export default class extends Controller {
  static targets = ["type", "points", "multiplier", "base", "bar", "status", "discard", "stepButton"]

  connect() {
    this.stepButtonTargets.forEach((button) => (button.hidden = false))
    this.formatter = new Intl.NumberFormat("es-AR", { maximumFractionDigits: 2 })
    this.refresh()
  }

  step({ params: { input, delta } }) {
    const field = document.getElementById(input)
    const min = Number(field.min)
    const max = Number(field.max)
    const current = this.#number(field.value) ?? Number(field.dataset.saved)
    // Redondea al múltiplo del paso para que 105 + 10 dé 110 y 2,3 + 0,5 dé 2,5.
    const next = delta > 0 ? Math.floor(current / delta) * delta + delta : Math.ceil(current / -delta) * -delta + delta
    field.value = this.#round(Math.min(max, Math.max(min, next)))
    field.dispatchEvent(new Event("input", { bubbles: true }))
  }

  discard() {
    this.#fields.forEach((field) => (field.value = field.dataset.saved))
    this.refresh()
  }

  refresh() {
    const multipliers = Object.fromEntries(
      this.multiplierTargets.map((field) => [field.dataset.difficulty, this.#validNumber(field)])
    )

    this.baseTargets.forEach((cell) => {
      const points = this.#validNumber(cell.closest("[data-type]").querySelector("input"))
      const multiplier = multipliers[cell.dataset.difficulty]
      cell.textContent = points === null || multiplier === null ? "—" : this.formatter.format(points * multiplier)
    })

    let changed = 0
    let invalid = 0
    this.#fields.forEach((field) => {
      const card = field.closest("[data-scoring-editor-target~='type']")
      const isChanged = this.#number(field.value) !== Number(field.dataset.saved)
      const isInvalid = !field.checkValidity()
      card.classList.toggle("is-changed", isChanged)
      card.classList.toggle("is-invalid", isInvalid)
      field.toggleAttribute("aria-invalid", isInvalid)
      if (isChanged) changed++
      if (isInvalid) invalid++
    })

    this.barTarget.classList.toggle("is-dirty", changed > 0)
    this.discardTarget.hidden = changed === 0
    this.statusTarget.textContent = this.#statusText(changed, invalid)
  }

  get #fields() {
    return [...this.pointsTargets, ...this.multiplierTargets]
  }

  #statusText(changed, invalid) {
    if (invalid > 0) return invalid === 1 ? "Hay 1 valor fuera de rango." : `Hay ${invalid} valores fuera de rango.`
    if (changed === 0) return "Sin cambios."
    return changed === 1 ? "1 cambio sin guardar." : `${changed} cambios sin guardar.`
  }

  #validNumber(field) {
    return field.checkValidity() ? this.#number(field.value) : null
  }

  #number(value) {
    if (value === "" || value === null) return null
    const number = Number(value)
    return Number.isFinite(number) ? number : null
  }

  #round(value) {
    return Math.round(value * 100) / 100
  }
}
