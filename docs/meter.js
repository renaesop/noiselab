// Sample short, overlapping, unweighted RMS windows. The browser exposes
// digital samples, with no microphone sensitivity or acoustic reference.
function rmsWindow(samples) {
  let energy = 0
  for (const x of samples) {
    if (!Number.isFinite(x)) return {warning: 'quiet'}
    if (Math.abs(x) >= 0.999) return {warning: 'clipped'}
    energy += x * x
  }
  const power = energy / samples.length
  return power > 1e-12 ? {db: 10 * Math.log10(power)} : {warning: 'quiet'}
}

function energyLevel(readings) {
  if (!readings.length) return null
  return 10 * Math.log10(readings.reduce((sum, db) => sum + 10 ** (db / 10), 0) / readings.length)
}

const nominal = 120
const points = 150
const ref = byId('reference')
const apply = byId('adjust')
const scenes = ['closed', 'open', 'knock']
let offset = nominal
let readings = []
let live = false

function display(value, decimals = 0) {
  return Number.isFinite(value) ? value.toFixed(decimals).replace(/^-/, '−') : '—'
}

function draw() {
  const raw = readings.at(-1)
  const valid = readings.filter(Number.isFinite)
  const average = energyLevel(valid)
  byId('value').textContent = Number.isFinite(raw) ? '≈ ' + display(raw + offset) : '—'
  byId('signal').textContent = display(raw, 1)
  byId('average').textContent = average === null ? '—' : display(average + offset)
  byId('highest').textContent = valid.length ? display(Math.max(...valid) + offset) : '—'
  // Show the most recent 150 checks. Keep a fixed 0–120 dB display range
  // and break the line wherever the microphone was silent or overloaded.
  const data = readings.slice(-points)
  let path = ''
  data.forEach((db, i) => {
    if (!Number.isFinite(db)) return
    const x = (points - data.length + i) * 4 + 2
    const y = Math.round(120 - Math.min(120, Math.max(0, db + offset)))
    path += (Number.isFinite(data[i - 1]) ? 'L' : 'M') + x + ' ' + y + 'h1'
  })
  byId('trace').setAttribute('d', path)
}

function demo(scene = 'closed') {
  if (live && readings.some(Number.isFinite)) {
    byId('summary').textContent = byId('average').textContent + ' / ' + byId('highest').textContent + ' dB'
    byId('previous').hidden = false
  }
  live = false
  offset = nominal
  ref.value = ''
  byId('calibration').hidden = true
  byId('feedback').textContent = ''
  byId('basis').textContent = messages.estimate
  scenes.forEach(name => byId(name).setAttribute('aria-pressed', String(scene === name)))
  readings = Array.from({length: points}, (_, i) => {
    const rise = scene === 'open' && i >= 70 ? 16 : 0
    const knock = scene === 'knock' && i >= 137 ? 31 * Math.exp(-(i - 137) / 4) : 0
    return 34 + Math.sin(i / 2) * 1.2 + Math.sin(i * 1.7) + rise + knock - nominal
  })
  draw()
}

function adjust() {
  if (!live) return
  const value = ref.valueAsNumber
  const recent = readings.slice(-20)
  if (!Number.isFinite(value) || value < 20 || value > 110) {
    byId('feedback').textContent = messages.invalid
    return
  }
  if (recent.length < 20 || !recent.every(Number.isFinite) || Math.max(...recent) - Math.min(...recent) > 3) {
    byId('feedback').textContent = messages.unstable
    return
  }
  offset = value - energyLevel(recent)
  byId('basis').textContent = messages.adjusted
  byId('feedback').textContent = messages.applied
  draw()
}

attachMicrophone({
  reset: demo,
  clear() {
    readings = []
    byId('previous').hidden = true
    byId('summary').textContent = ''
    draw()
  },
  prepare(analyzer) {
    live = true
    byId('calibration').hidden = false
    const samples = new Float32Array(analyzer.fftSize)
    return () => {
      analyzer.getFloatTimeDomainData(samples)
      const frame = rmsWindow(samples)
      readings.push(frame.db)
      draw()
      return frame.warning ? messages[frame.warning] : messages.listening
    }
  }
})
for (const scene of scenes) {
  const button = byId(scene)
  button.disabled = false
  button.addEventListener('click', () => {
    demo(scene)
    statusLine.textContent = messages[scene]
  })
}
apply.addEventListener('click', adjust)
demo()
