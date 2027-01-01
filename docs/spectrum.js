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

const tone = byId('tone')
const fan = byId('fan')
const colors = ['low', 'mid', 'high']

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

attachMicrophone({
  reset: demo,
  clear: () => draw(null),
  prepare(analyzer, rate) {
    const values = new Float32Array(analyzer.frequencyBinCount)
    return () => {
      analyzer.getFloatFrequencyData(values)
      const frame = analyze(values, rate)
      draw(frame)
      return frame ? messages.listening : messages.quiet
    }
  }
})
tone.addEventListener('input', demo)
fan.addEventListener('click', () => {
  fan.setAttribute('aria-pressed', String(fan.getAttribute('aria-pressed') !== 'true'))
  demo()
})
fan.disabled = false
demo()
