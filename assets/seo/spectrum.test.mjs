import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'
import assert from 'node:assert/strict'

const program = readFileSync('docs/spectrum.js', 'utf8')
const measure = runInNewContext(program.split('const byId =')[0] + '\n;analyze')
function spectrum(rate, peaks) {
  const bins = new Float32Array(4096).fill(-Infinity)
  for (const [frequency, db] of peaks) {
    const index = Math.round(8192 * frequency / rate)
    bins[index] = db
  }
  return bins
}

// Test log-power interpolation using samples of a Blackman-windowed sine.
// Only the bins around the peak are needed here. No sound is played.
function windowedTone(rate, hz) {
  const size = 8192
  const bins = new Float32Array(size / 2).fill(-Infinity)
  const center = Math.round(hz * size / rate)
  for (let k = center - 3; k <= center + 3; k++) {
    let x = 0, y = 0
    for (let i = 0; i < size; i++) {
      const t = 2 * Math.PI * i / size
      const w = 0.42 - 0.5 * Math.cos(t) + 0.08 * Math.cos(2 * t)
      const value = w * Math.sin(t * hz * size / rate)
      x += value * Math.cos(t * k)
      y += value * Math.sin(t * k)
    }
    bins[k] = 20 * Math.log10(Math.hypot(x, y) / size)
  }
  return bins
}
for (const rate of [32000, 44100, 48000, 96000]) {
  for (const hz of [60, 100, 180, 443, 1067, 3100, 12000]) {
    const frame = measure(windowedTone(rate, hz), rate)
    assert.ok(Math.abs(frame.hz - hz) <= 1, JSON.stringify({rate,hz,measured:frame.hz}))
    assert.equal(Math.max(...frame.bars), 1)
    assert.ok(frame.fractions[hz < 250 ? 0 : hz < 2000 ? 1 : 2] > 0.99)
  }
}
assert.equal(measure(spectrum(48000, []), 48000), null)
assert.equal(measure(spectrum(48000, [[0,0],[10,0],[22000,0],[100,-130],[500,NaN]]),48000),null)
const mixed = measure(spectrum(40960, [[200,-20],[250,-30],[2000,-40]]), 40960)
for (const [i, power] of [100,10,1].entries()) {
  assert.ok(Math.abs(mixed.fractions[i] - power / 111) < 1e-8)
}
for (const [hz, expected] of [[20,0],[245,0],[250,1],[1995,1],[2000,2],[20000,2]]) {
  const frame = measure(spectrum(40960, [[hz,-35]]), 40960)
  assert.equal(frame.fractions[expected],1)
  assert.equal(frame.bands[frame.bars.indexOf(1)],expected)
}

function element() {
  const attrs = {}
  return {
    disabled: true, hidden: false, value: '',
    get valueAsNumber() { return Number(this.value) },
    setAttribute(name, value) { attrs[name] = value },
    getAttribute(name) { return attrs[name] },
    addEventListener(name, listener) { this[name] = listener }
  }
}
function harness(html) {
  const nodes = Object.fromEntries([...html.matchAll(/ id="([^"]+)"/g)].map(m => [m[1], element()]))
  const msg = Object.fromEntries([...html.matchAll(/data-([a-z]+)="([^"]+)"/g)].map(m => [m[1],m[2]]))
  assert.equal(Object.keys(msg).length, 14)
  nodes.scope.dataset = msg
  nodes.tone.value = html.match(/id="tone".*? value="(\d+)"/)[1]
  nodes.fan.setAttribute('aria-pressed', html.match(/id="fan" aria-pressed="(\w+)"/)[1])
  const timers = new Map()
  let next = 0
  function schedule(callback, time) { timers.set(++next, {callback, time}); return next }
  function tick(ms) {
    const timer = [...timers.values()].find(t => t.time === ms)
    assert.ok(timer, 'Expected timer ' + ms)
    timer.callback()
  }
  const requests = [], contexts = []
  const state = { data: spectrum(44100, [[441,-25]]) }
  class AudioContext {
    constructor() {
      contexts.push(this)
      this.sampleRate = 44100
      this.state = 'running'
    }
    async resume() {}
    async close() { this.state = 'closed' }
    createAnalyser() {
      return { frequencyBinCount:4096, getFloatFrequencyData: values => values.set(state.data) }
    }
    createMediaStreamSource(stream) {
      assert.ok(stream.getTracks().length)
      return { connect: node => assert.equal(node.fftSize,8192) }
    }
  }
  function getUserMedia(options) {
    assert.equal(options.video, false)
    assert.equal(options.audio.echoCancellation, false)
    const track = {...element(), stopped:false, stop() {this.stopped = true}}
    return new Promise((resolve,reject) => {
      requests.push({track, grant:()=>resolve({getTracks:()=>[track]}), deny:()=>reject({name:'NotAllowedError'})})
    })
  }
  const window = {...element(), AudioContext, isSecureContext:true}
  const document = {...element(), getElementById:id=>nodes[id]}
  runInNewContext(program, {
    document, window, navigator:{mediaDevices:{getUserMedia}}, performance:{now:()=>0},
    setInterval:schedule, clearInterval:id=>timers.delete(id),
    setTimeout:schedule, clearTimeout:id=>timers.delete(id)
  })
  const clean = () => {
    assert.equal(timers.size, 0)
    assert.ok(contexts.every(c => c.state === 'closed'))
    assert.equal(nodes.mode.textContent, msg.demo)
    assert.equal(nodes.example.hidden, false)
    assert.equal(nodes.microphone.textContent, msg.start)
  }
  return {nodes,window,document,msg,tick,requests,contexts,state,clean}
}

for (const folder of ['', 'en/', 'zh-Hant/', 'ja/']) {
  const html = readFileSync('docs/' + folder + 'tools/spectrum-analyzer/index.html', 'utf8')
  const {nodes,document,window,msg,tick,requests,contexts,state,clean} = harness(html)
  const {fan,tone,peak,microphone,status} = nodes
  assert.equal(peak.textContent,'≈ 180 Hz')
  assert.equal(fan.disabled || tone.disabled || microphone.disabled,false)
  for (let n=60; n<=500; n++) {
    tone.value=String(n)
    tone.input()
    assert.equal(peak.textContent,'≈ ' + n + ' Hz')
  }
  fan.click()
  assert.equal(peak.textContent,'≈ 1050 Hz')
  assert.equal(tone.disabled,true)
  fan.click()
  assert.equal(tone.disabled,false)
  assert.equal(requests.length + contexts.length,0)
  window.isSecureContext = false
  await microphone.click()
  assert.equal(status.textContent,msg.unavailable)
  assert.equal(requests.length,0)
  window.isSecureContext = true

  const denied = microphone.click()
  requests.at(-1).deny()
  await denied
  assert.equal(status.textContent,msg.denied)
  clean()
  const pending = microphone.click()
  const late = requests.at(-1)
  await microphone.click()
  clean()
  const active = microphone.click()
  const accepted = requests.at(-1)
  late.grant()
  await pending
  assert.equal(late.track.stopped,true)
  accepted.grant()
  await active
  assert.equal(nodes.mode.textContent,msg.live)
  assert.equal(nodes.example.hidden,true)
  tick(100)
  assert.equal(peak.textContent,'≈ 441 Hz')
  state.data = spectrum(44100,[])
  tick(100)
  assert.equal(peak.textContent,'—')
  assert.equal(status.textContent,msg.quiet)
  await microphone.click()
  assert.equal(accepted.track.stopped,true)
  clean()

  for (const action of ['timeout','hidden','pagehide','ended','suspended','expired']) {
    const result = microphone.click()
    const request = requests.at(-1)
    if (action === 'timeout') tick(30000)
    request.grant()
    await result
    if (action === 'hidden') {
      document.hidden = true
      document.visibilitychange()
      document.hidden = false
    }
    if (action === 'pagehide') window.pagehide()
    if (action === 'ended') request.track.ended()
    if (action === 'suspended') { contexts.at(-1).state='suspended'; tick(100) }
    if (action === 'expired') tick(60000)
    assert.equal(request.track.stopped,true,action)
    clean()
  }
}
console.log('Spectrum checks passed: 28 windowed tones, band edges, mixtures, 1,764 silent examples and four localized microphone lifecycles')
