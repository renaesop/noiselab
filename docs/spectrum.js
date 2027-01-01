// The demo models an FFT directly. No audio context or permission until a click.
const binCount = 4096
const barCount = 72
const sampleRate = 48000

function example(tone, running) {
  const data = new Float32Array(binCount)
  const step = sampleRate / (binCount * 2)
  for (let i = 0; i < data.length; i++) {
    // Fixed background, so a change in the chart comes from the switch.
    data[i] = -93 + 6 * Math.sin(i * 0.27) + 5 * Math.cos(i * 0.83)
  }
  function addPeak(hz, level) {
    const center = hz / step
    for (let i = Math.floor(center) - 3; i <= Math.ceil(center) + 3; i++) {
      data[i] = Math.max(data[i], level - 5 * (i - center) ** 2)
    }
  }
  addPeak(1050, -49)
  addPeak(3100, -55)
  if (running) {
    addPeak(tone, -35)
    addPeak(tone * 2, -46)
  }
  return data
}

// Web Audio gives a dB value per FFT bin. Sum linear power for the three
// bands, and keep the strongest bin per visual column to reveal narrow peaks.
function analyze(data, rate) {
  const step = rate / (data.length * 2)
  const first = Math.ceil(20 / step)
  const last = Math.min(data.length - 1, Math.floor(20000 / step))
  const energy = [0, 0, 0]
  const bars = Array(barCount).fill(-Infinity)
  const bands = Array(barCount).fill(0)
  let top = -Infinity
  let index = 0
  for (let i = first; i <= last; i++) {
    const db = data[i]
    if (!Number.isFinite(db)) continue
    const hz = i * step
    const band = hz < 250 ? 0 : hz < 2000 ? 1 : 2
    energy[band] += 10 ** (db / 10)
    const x = Math.min(barCount - 1, Math.floor(barCount * Math.log10(hz / 20) / 3))
    if (db > bars[x]) {
      bars[x] = db
      bands[x] = band
    }
    if (db > top) {
      top = db
      index = i
    }
  }
  const total = energy[0] + energy[1] + energy[2]
  if (total <= 1e-12 || !Number.isFinite(total)) return null

  // Refine the strongest bin with a three-point quadratic fit in log power.
  const left = data[index - 1]
  const right = data[index + 1]
  const slope = left - 2 * top + right
  const offset = index > first && index < last && Number.isFinite(slope) && slope < 0
    ? Math.max(-0.5, Math.min(0.5, 0.5 * (left - right) / slope)) : 0
  return {
    hz: Math.round((index + offset) * step),
    bands,
    fractions: energy.map(value => value / total),
    bars: bars.map(db => Math.max(0, 1 + (db - top) / 60))
  }
}

const byId = id => document.getElementById(id)
const statusLine = byId('status')
const mic = byId('microphone')
const tone = byId('tone')
const fan = byId('fan')
const messages = byId('scope').dataset
const colors = ['low', 'mid', 'high']
let current = null

function draw(frame) {
  byId('peak').textContent = frame ? '≈ ' + frame.hz + ' Hz' : '—'
  const paths = ['', '', '']
  if (frame) {
    frame.bars.forEach((height, i) => {
      if (!height) return
      const center = (i + 0.5) / barCount
      paths[frame.bands[i]] += 'M' + (center * 600).toFixed(1) + ' 180v-' + Math.round(height * 174)
    })
  }
  colors.forEach((band, i) => {
    byId(band + '-bars').setAttribute('d', paths[i])
    byId(band + '-share').textContent = frame ? (100 * frame.fractions[i]).toFixed(1) + '%' : '—'
  })
}

function demo() {
  const running = fan.getAttribute('aria-pressed') === 'true'
  tone.disabled = !running
  byId('tone-value').textContent = tone.value + ' Hz'
  tone.setAttribute('aria-valuetext', tone.value + ' Hz')
  draw(analyze(example(tone.valueAsNumber, running), sampleRate))
}

function stop(message = messages.stopped) {
  if (!current) return
  const session = current
  current = null
  clearTimeout(session.limit)
  clearInterval(session.poll)
  session.stream?.getTracks().forEach(track => track.stop())
  session.context?.close().catch(() => {})
  mic.textContent = messages.start
  byId('example').hidden = false
  byId('mode').textContent = messages.demo
  statusLine.textContent = message
  demo()
}

async function start() {
  const Audio = window.AudioContext || window.webkitAudioContext
  if (!Audio || !navigator.mediaDevices?.getUserMedia || !window.isSecureContext) {
    statusLine.textContent = messages.unavailable
    return
  }
  const session = {}
  current = session
  mic.textContent = messages.stop
  byId('example').hidden = true
  byId('mode').textContent = messages.waiting
  statusLine.textContent = messages.permission
  draw(null)
  try {
    // Both requests start inside the original user gesture, including on Safari.
    const context = session.context = new Audio()
    session.limit = setTimeout(() => stop(messages.timeout), 30000)
    const permission = navigator.mediaDevices.getUserMedia({
      audio: {echoCancellation: false, noiseSuppression: false, autoGainControl: false},
      video: false
    }).then(stream => {
      // A dismissed or superseded prompt can resolve long after Stop.
      if (current !== session) {
        stream.getTracks().forEach(track => track.stop())
        return
      }
      session.stream = stream
      for (const track of stream.getTracks()) {
        track.addEventListener('ended', () => {
          if (current === session) stop(messages.interrupted)
        })
      }
    })
    await Promise.all([permission, context.resume()])
    if (current !== session) return
    if (document.hidden) return stop()
    const analyzer = context.createAnalyser()
    analyzer.fftSize = binCount * 2
    analyzer.smoothingTimeConstant = 0.55
    session.input = context.createMediaStreamSource(session.stream)
    session.input.connect(analyzer) // No speaker connection.
    const values = new Float32Array(analyzer.frequencyBinCount)
    clearTimeout(session.limit)
    session.limit = setTimeout(() => stop(messages.finished), 60000)
    byId('mode').textContent = messages.live
    const end = performance.now() + 60000
    session.poll = setInterval(() => {
      if (current !== session) return
      if (document.hidden || performance.now() >= end) return stop(messages.finished)
      if (context.state !== 'running') return stop(messages.interrupted)
      try {
        analyzer.getFloatFrequencyData(values)
        const frame = analyze(values, context.sampleRate)
        draw(frame)
        const text = frame ? messages.listening : messages.quiet
        if (statusLine.textContent !== text) statusLine.textContent = text
      } catch {
        stop(messages.interrupted)
      }
    }, 100)
    statusLine.textContent = messages.listening
  } catch (error) {
    if (current === session) stop(error.name === 'NotAllowedError' ? messages.denied : messages.unavailable)
  }
}

mic.addEventListener('click', () => current ? stop() : start())
tone.addEventListener('input', demo)
fan.addEventListener('click', () => {
  fan.setAttribute('aria-pressed', String(fan.getAttribute('aria-pressed') !== 'true'))
  demo()
})
document.addEventListener('visibilitychange', () => { if (document.hidden) stop() })
window.addEventListener('pagehide', () => stop())
fan.disabled = false
mic.disabled = false
demo()
