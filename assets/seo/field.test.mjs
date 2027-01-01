import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { harness, element } from './browser.mjs'

const meter = readFileSync('docs/meter.js', 'utf8')
const map = readFileSync('docs/noise-map.js', 'utf8')
const { rmsWindow, energyLevel } = runInNewContext(
  meter.split('const nominal =')[0] + '\n;({ rmsWindow, energyLevel })'
)

test('RMS windows, logarithmic averages and excluded samples', () => {
  for (const db of [-110, -95, -60, -30, -10, -4]) {
    const amplitude = Math.SQRT2 * 10 ** (db / 20)
    const sine = Float32Array.from({ length: 8192 }, (_, i) => amplitude * Math.sin(i * Math.PI / 32))
    assert.ok(Math.abs(rmsWindow(sine).db - db) < 0.00001)
  }
  assert.equal(rmsWindow([1, 0, 0]).warning, 'clipped')
  assert.equal(rmsWindow([0, -0.999]).warning, 'clipped')
  for (const data of [[0], [], [NaN], [1e-8], [Infinity]]) assert.equal(rmsWindow(data).warning, 'quiet')
  assert.equal(energyLevel([]), null)
  assert.ok(Math.abs(energyLevel([-30,-60]) - (-33.00596)) < 0.00001)
})

for (const locale of ['', 'zh-Hant/', 'en/', 'ja/']) {
  const tool = name => readFileSync('docs/' + locale + 'tools/' + name + '/index.html', 'utf8')
  const html = tool('decibel-meter')
  test(locale + 'meter demo, transients, reference and reset', async () => {
    const {nodes, requests, contexts, state, msg, tick, clean} = harness(html, meter)
    const {value, signal, average, highest, reference, adjust, feedback, microphone} = nodes
    assert.equal(nodes.closed.getAttribute('aria-pressed'), 'true')
    nodes.open.click()
    assert.equal(+highest.textContent - 34 > 14, true)
    nodes.knock.click()
    assert.ok(+highest.textContent - +average.textContent > 10)
    assert.equal(requests.length + contexts.length, 0)
    const pending = microphone.click()
    assert.equal(value.textContent, '—')
    requests[0].grant()
    await pending
    const read = (amplitude, count = 1) => {
      state.sample = amplitude
      for (let i = 0; i < count; i++) tick(100)
    }
    read(0)
    assert.equal(nodes.status.textContent, msg.quiet)
    assert.equal(highest.textContent, '—')
    read(0.001)
    assert.equal(value.textContent, '≈ 60')
    assert.equal(signal.textContent, '−60.0')
    read(10 ** (-30 / 20))
    assert.equal(value.textContent, '≈ 90')
    assert.equal(signal.textContent, '−30.0')
    assert.equal(average.textContent, '87')
    read(-1)
    assert.equal(nodes.status.textContent, msg.clipped)
    assert.equal(value.textContent, '—')
    assert.equal(highest.textContent, '90')
    for (const input of ['0', '111', 'abc', '']) {
      reference.value = input
      adjust.click()
      assert.equal(feedback.textContent, msg.invalid)
    }
    reference.value = '42'
    read(0.001, 19)
    adjust.click()
    assert.equal(feedback.textContent, msg.unstable)
    read(0.001)
    adjust.click()
    assert.equal(feedback.textContent, msg.applied)
    assert.equal(value.textContent, '≈ 42')
    assert.equal(highest.textContent, '72')
    assert.equal(nodes.previous.hidden, true)
    read(0.001, 160)
    assert.ok(nodes.trace.getAttribute('d').length < 1800)
    await microphone.click()
    assert.ok(requests[0].track.stopped)
    assert.equal(nodes.previous.hidden, false)
    assert.ok(nodes.summary.textContent.endsWith(' / 72 dB'))
    assert.equal(reference.value, '')
    const again = microphone.click()
    assert.equal(nodes.previous.hidden, true)
    assert.equal(nodes.summary.textContent, '')
    requests[1].grant()
    await again
    read(0.001)
    assert.equal(value.textContent, '≈ 60')
    tick(60000)
    assert.equal(nodes.status.textContent, msg.finished)
    clean()
  })

  test(locale + 'no microphone leaks after rejection, late permission and interruptions', async () => {
    for (const action of ['deny', 'cancel', 'hidden', 'ended', 'pagehide', 'timeout', 'interrupted']) {
      const {nodes, requests, document, window, contexts, msg, tick, clean} = harness(html, meter)
      const pending = nodes.microphone.click()
      const request = requests[0]
      if (action === 'cancel') await nodes.microphone.click()
      if (action === 'timeout') tick(30000)
      if (action === 'deny') request.deny()
      else request.grant()
      await pending
      if (action === 'hidden') { document.hidden = true; document.visibilitychange() }
      if (action === 'pagehide') window.pagehide()
      if (action === 'ended') request.track.ended()
      if (action === 'interrupted') { contexts[0].state = 'interrupted'; tick(100) }
      if (action === 'deny') assert.equal(nodes.status.textContent, msg.denied)
      else assert.equal(request.track.stopped, true)
      clean()
    }
  })

  test(locale + 'map, all eight records and band totals without browser permissions', () => {
    const source = tool('noise-map')
    const nodes = {}
    for (const [,id, attrs, text] of source.matchAll(/ id="([^"]+)"([^>]*)>([^<]*)/g)) {
      nodes[id] = {...element(), textContent:text,
        dataset:Object.fromEntries([...attrs.matchAll(/data-(\w+)="([^"]+)"/g)].map(m => [m[1],m[2]]))}
    }
    runInNewContext(map, {document: {getElementById:id => nodes[id]}})
    assert.equal(nodes.reading.textContent, '67 dB(A)')
    const samples = {bedroom:[36,29], office:[56,41], cafe:[58,67], street:[73,61]}
    for (const [place, db] of Object.entries(samples)) {
      nodes[place].click()
      for (const [i, period] of ['morning', 'evening'].entries()) {
        nodes[period].click()
        assert.equal(nodes[place].getAttribute('aria-pressed'), 'true')
        assert.equal(nodes[period].getAttribute('aria-pressed'), 'true')
        assert.equal(nodes.place.textContent, nodes[place+'-name'].textContent)
        assert.equal(nodes.weather.textContent, nodes[period].dataset.weather)
        assert.ok(nodes.weather.textContent)
        assert.equal(nodes.reading.textContent, db[i] + ' dB(A)')
        assert.equal(nodes[period+'-value'].textContent, nodes.reading.textContent)
        assert.equal(parseInt(nodes.change.textContent.replace('−','-')), db[i] - db[1-i])
        let total = 0
        for (const name of ['low','mid','high']) {
          const bar = nodes[name+'-bar']
          assert.equal(+bar.getAttribute('x'), total)
          assert.equal(nodes[name+'-share'].textContent, bar.getAttribute('width') + '%')
          total += +bar.getAttribute('width')
        }
        assert.equal(total, 100)
      }
    }
  })
}
