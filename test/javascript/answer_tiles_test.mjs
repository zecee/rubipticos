import test from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import vm from "node:vm"

const source = readFileSync(new URL("../../app/javascript/controllers/answer_tiles_controller.js", import.meta.url), "utf8")

function buildTiles(count = 5) {
  const context = vm.createContext({ Controller: class {} })
  vm.runInContext(source.replace(/^import .*$/m, "")
    .replace("export default class", "globalThis.AnswerTiles = class"), context)
  const controller = new context.AnswerTiles()
  const state = { focused: null }
  controller.letterTargets = Array.from({ length: count }, (_, index) => ({
    value: "",
    focus() { state.focused = index },
    select() {}
  }))
  controller.answerTarget = { value: "" }
  controller.connect()
  return { controller, state, letters: controller.letterTargets }
}

test("typing advances through squares and preserves accented letters and Ñ", () => {
  const { controller, state, letters } = buildTiles(4)
  for (const [index, letter] of ["n", "i", "n\u0303", "ó"].entries()) {
    letters[index].value = letter
    controller.input({ target: letters[index] })
    assert.equal(state.focused, Math.min(index + 1, 3))
  }
  assert.equal(controller.answerTarget.value, "NIÑÓ")
  assert.equal(letters[2].value, "Ñ")
})

test("pasting a whole answer ignores spaces and punctuation and fits available squares", () => {
  const { controller, letters } = buildTiles()
  let prevented = false
  controller.paste({
    target: letters[0],
    clipboardData: { getData: () => " ¡ca-ñón! extra " },
    preventDefault() { prevented = true }
  })
  assert.equal(prevented, true)
  assert.equal(controller.answerTarget.value, "CAÑÓN")
  assert.ok(letters.every(letter => Array.from(letter.value).length === 1))
})

test("pasting from a middle square leaves earlier letters intact", () => {
  const { controller, letters, state } = buildTiles()
  controller.write(letters[0], "casas")
  controller.write(letters[2], "ñón")
  assert.equal(controller.answerTarget.value, "CAÑÓN")
  assert.equal(state.focused, 4)
})

test("arrows navigate and backspace on an empty square clears the previous letter", () => {
  const { controller, letters, state } = buildTiles()
  controller.write(letters[0], "ca")
  const key = (index, value) => controller.keydown({ target: letters[index], key: value, preventDefault() {} })
  key(2, "Backspace")
  assert.equal(letters[1].value, "")
  assert.equal(controller.answerTarget.value, "C")
  assert.equal(state.focused, 1)
  key(1, "ArrowLeft")
  assert.equal(state.focused, 0)
  key(0, "ArrowLeft")
  assert.equal(state.focused, 0)
  key(0, "ArrowRight")
  assert.equal(state.focused, 1)
})

test("deleting clears the submitted answer and composition waits until the letter is complete", () => {
  const { controller, letters } = buildTiles()
  letters[0].value = "n"
  controller.input({ target: letters[0], isComposing: true })
  assert.equal(controller.answerTarget.value, "")
  letters[0].value = "ñ"
  controller.input({ target: letters[0], isComposing: false })
  assert.equal(controller.answerTarget.value, "Ñ")
  letters[0].value = ""
  controller.input({ target: letters[0] })
  assert.equal(controller.answerTarget.value, "")
})
