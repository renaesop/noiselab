import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'
import assert from 'node:assert/strict'

const source = readFileSync('docs/combine.js', 'utf8')
const presets = '[data-levels]'
const read = (html, pattern) => {
  const match = html.match(pattern)
  assert.ok(match, String(pattern))
  return match[1]
}

for (const folder of ['', 'en/', 'zh-Hant/', 'ja/']) {
  const html = readFileSync('docs/' + folder + 'tools/decibel-calculator/index.html', 'utf8')
  assert.match(html, /<script src="\/noiselab\/combine.js" defer><\/script>/)
  const ids = [...html.matchAll(/ id="([^"]+)"/g)].map(m => m[1])
  assert.equal(new Set(ids).size, ids.length)
  const nodes = Object.fromEntries(ids.map(id => ['#' + id, {style: {}}]))
  const sliders = ['level-a', 'level-b'].map(id => {
    const tag = read(html, new RegExp('(<input id="' + id + '"[^>]+>)'))
    assert.match(tag, /min="0" max="120" step="1" value="60" disabled/)
    assert.ok(html.includes('<label for="' + id + '">'))
    const slider = {
      id, value: read(tag, /value="(\d+)"/), disabled: true,
      get valueAsNumber() { return Number(this.value) },
      addEventListener(event, fn) { assert.equal(event, 'input'); this.change = fn },
      setAttribute(name, value) { assert.equal(name, 'aria-valuetext'); this.aria = value }
    }
    nodes['#' + id] = slider
    return slider
  })
  const buttons = [...html.matchAll(/data-levels="([\d,]+)" disabled>/g)].map(m => ({
    dataset: {levels: m[1]}, disabled: true,
    addEventListener(event, fn) { assert.equal(event, 'click'); this.click = fn }
  }))
  assert.equal(buttons.length, 3)
  runInNewContext(source, { document: {
    querySelector: key => nodes[key],
    querySelectorAll(key) { assert.equal(key, presets); return buttons }
  }})
  assert.equal(nodes['#total'].textContent, read(html, /<output [^>]*>([^<]+)/))
  assert.equal(nodes['#gain'].textContent, read(html, /id="gain">([^<]+)/))
  assert.ok([...sliders, ...buttons].every(el => !el.disabled))

  const [a, b] = sliders
  const check = (x, y) => {
    const powerA = 10 ** (x / 10)
    const powerB = 10 ** (y / 10)
    const level = 10 * Math.log10(powerA + powerB)
    const gain = level - Math.max(x, y)
    const proportion = parseFloat(nodes['#share-a'].style.width) / 100
    assert.ok(Math.abs(proportion - powerA / (powerA + powerB)) < 1e-12)
    assert.equal(nodes['#total'].textContent, level.toFixed(1) + ' dB')
    assert.equal(nodes['#gain'].textContent, gain < 0.05 ? '<0.1 dB' : '+' + gain.toFixed(1) + ' dB')
    assert.equal(a.aria, x + ' dB')
    assert.equal(b.aria, y + ' dB')
    assert.equal(nodes['#level-a-value'].textContent, a.aria)
    assert.equal(nodes['#level-b-value'].textContent, b.aria)
  }
  for (let x = 0; x <= 120; x++) {
    a.value = String(x)
    a.change()
    check(x, b.valueAsNumber)
    for (let y = 0; y <= 120; y++) {
      b.value = String(y)
      b.change()
      check(x, y)
    }
  }
  for (const button of buttons) {
    button.click()
    check(...button.dataset.levels.split(',').map(Number))
  }
  buttons[1].click()
  assert.equal(nodes['#total'].textContent, '60.4 dB')
  assert.equal(nodes['#level-b-share'].textContent, '9.1%')
  buttons[2].click()
  assert.equal(nodes['#gain'].textContent, '<0.1 dB')
  assert.equal(nodes['#level-a-share'].textContent, '0.1%')
}
console.log('Four calculators passed all 58,564 slider pairs and every preset')
