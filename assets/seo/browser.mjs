import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'
import assert from 'node:assert/strict'

export function element() {
  const attrs = {}
  return {
    disabled: true, hidden: false, value: '',
    get valueAsNumber() { return Number(this.value) },
    setAttribute(name, value) { attrs[name] = value },
    getAttribute(name) { return attrs[name] },
    addEventListener(name, listener) { this[name] = listener }
  }
}
export function harness(html, script) {
  const nodes = Object.fromEntries([...html.matchAll(/ id="([^"]+)"/g)].map(m => [m[1], element()]))
  const msg = Object.fromEntries([...html.matchAll(/data-([a-z]+)="([^"]+)"/g)].map(m => [m[1],m[2]]))
  assert.ok(Object.keys(msg).length >= 14)
  nodes.scope.dataset = msg
  if (nodes.tone) nodes.tone.value = html.match(/id="tone".*? value="(\d+)"/)[1]
  if (nodes.fan) nodes.fan.setAttribute('aria-pressed', html.match(/id="fan" aria-pressed="(\w+)"/)[1])
  const timers = new Map()
  let next = 0
  function schedule(callback, time) { timers.set(++next, {callback, time}); return next }
  function tick(ms) {
    const timer = [...timers.values()].find(t => t.time === ms)
    assert.ok(timer, 'Expected timer ' + ms)
    timer.callback()
  }
  const requests = [], contexts = []
  const state = { data: null }
  class AudioContext {
    constructor() {
      contexts.push(this)
      this.sampleRate = 44100
      this.state = 'running'
    }
    async resume() {}
    async close() { this.state = 'closed' }
    createAnalyser() {
      return { frequencyBinCount:4096, getFloatFrequencyData: values => values.set(state.data),
        getFloatTimeDomainData: values => values.fill(state.sample) }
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
  runInNewContext(readFileSync('docs/microphone.js', 'utf8') + '\n' + script, {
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
