import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'
import assert from 'node:assert/strict'
const source = readFileSync('docs/difference.js', 'utf8')
for (const dir of ['', 'en/', 'zh-Hant/', 'ja/']) {
  for (const article of ['measure-noise-iphone', 'negative-dbfs']) {
    const html = readFileSync('docs/' + dir + 'guides/' + article + '/index.html', 'utf8')
    const base = Number(html.match(/data-base="(-?\d+)"/)[1])
    const value = {}, output = {}
    let callback
    const slider = {
      disabled: true, closest: () => ({dataset: {base}}),
      addEventListener: (type, fn) => {assert.equal(type, 'input'); callback = fn}
    }
    const nodes = {'#reading': slider, '#value': value, 'output[for="reading"]': output}
    const [min, max, start] = html.match(/min="(-?\d+)" max="(-?\d+)" value="(-?\d+)"/).slice(1).map(Number)
    function choose(n) {slider.valueAsNumber = n; slider.value = String(n)}
    choose(start)
    runInNewContext(source, {document: {querySelector: key => nodes[key]}})
    assert.equal(output.textContent, html.match(/<output for="reading">([^<]+)/)[1])
    assert.equal(slider.disabled, false)
    for (let n = min; n <= max; n++) {
      choose(n)
      callback()
      assert.equal(value.textContent, String(n))
      assert.equal(output.textContent, (n > base ? '+' : '') + (n - base) + ' dB')
    }
  }
}
console.log('All eight examples passed, including zero and negative changes')
