import test from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import vm from "node:vm"

const bootstrap = readFileSync(new URL("../../app/javascript/theme.js", import.meta.url), "utf8")
const source = readFileSync(new URL("../../app/javascript/controllers/theme_controller.js", import.meta.url), "utf8")

function buildTheme({ preference, systemDark = false, blockedStorage = false } = {}) {
  const saved = new Map(preference ? [["rubipticos-theme", preference]] : [])
  const listeners = new Set()
  const system = {
    matches: systemDark,
    addEventListener(event, listener) { listeners.add(listener) },
    removeEventListener(event, listener) { listeners.delete(listener) }
  }
  const root = { dataset: {} }
  const meta = { content: "#faf8f3" }
  const context = vm.createContext({
    Controller: class {},
    document: { documentElement: root, querySelector: () => meta },
    window: {
      matchMedia: () => system,
      localStorage: {
        getItem(key) {
          if (blockedStorage) throw new Error("Storage unavailable")
          return saved.get(key) ?? null
        },
        setItem(key, value) {
          if (blockedStorage) throw new Error("Storage unavailable")
          saved.set(key, value)
        }
      }
    }
  })
  vm.runInContext(bootstrap, context)
  vm.runInContext(source.replace(/^import .*$/m, "")
    .replace("export default class", "globalThis.ThemeController = class"), context)

  function connect() {
    const controller = new context.ThemeController()
    controller.buttonTarget = {
      hidden: true,
      setAttribute(key, value) { this[key] = value }
    }
    controller.iconTarget = { textContent: "" }
    controller.connect()
    return controller
  }

  return { root, meta, saved, listeners, system, connect }
}

test("the initial render follows the system theme unless a valid preference was saved", () => {
  const dark = buildTheme({ systemDark: true })
  assert.equal(dark.root.dataset.theme, "dark")
  assert.equal(dark.meta.content, "#19181c")

  const light = buildTheme({ systemDark: true, preference: "light" })
  assert.equal(light.root.dataset.theme, "light")
  assert.equal(light.meta.content, "#faf8f3")

  assert.equal(buildTheme({ preference: "invalid", systemDark: true }).root.dataset.theme, "dark")
  assert.equal(buildTheme({ preference: "dark" }).root.dataset.theme, "dark")
})

test("toggling updates accessibility state and preserves the choice across navigation", () => {
  const theme = buildTheme()
  const controller = theme.connect()
  assert.equal(controller.buttonTarget.hidden, false)
  assert.equal(controller.buttonTarget["aria-pressed"], "false")

  controller.toggle()
  assert.equal(theme.root.dataset.theme, "dark")
  assert.equal(theme.meta.content, "#19181c")
  assert.equal(theme.saved.get("rubipticos-theme"), "dark")
  assert.equal(controller.buttonTarget["aria-pressed"], "true")
  assert.equal(controller.buttonTarget.title, "Activar modo claro")
  assert.equal(controller.iconTarget.textContent, "☀")

  controller.disconnect()
  const nextPage = theme.connect()
  assert.equal(theme.root.dataset.theme, "dark")
  nextPage.toggle()
  assert.equal(theme.root.dataset.theme, "light")
  assert.equal(theme.saved.get("rubipticos-theme"), "light")
  assert.equal(nextPage.buttonTarget.title, "Activar modo oscuro")
})

test("system changes apply until the player chooses a theme and listeners are released", () => {
  const theme = buildTheme()
  const controller = theme.connect()
  theme.system.matches = true
  theme.listeners.forEach(listener => listener())
  assert.equal(theme.root.dataset.theme, "dark")

  controller.toggle()
  theme.listeners.forEach(listener => listener())
  assert.equal(theme.root.dataset.theme, "light")

  controller.disconnect()
  assert.equal(theme.listeners.size, 0)
})

test("changes made in another tab restore the shared preference", () => {
  const theme = buildTheme()
  const controller = theme.connect()
  theme.saved.set("rubipticos-theme", "dark")
  controller.restore()
  assert.equal(theme.root.dataset.theme, "dark")
  assert.equal(controller.buttonTarget["aria-pressed"], "true")

  theme.saved.delete("rubipticos-theme")
  controller.restore()
  assert.equal(theme.root.dataset.theme, "light")
})

test("blocked browser storage still allows the initial system theme and manual switching", () => {
  const theme = buildTheme({ systemDark: true, blockedStorage: true })
  const controller = theme.connect()
  assert.equal(theme.root.dataset.theme, "dark")

  controller.toggle()
  assert.equal(theme.root.dataset.theme, "light")
  assert.equal(theme.meta.content, "#faf8f3")
})
