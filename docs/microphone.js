// Shared by the meter and frequency analyzer. Never route input to the speakers.
const byId = id => document.getElementById(id)
const statusLine = byId('status')
const mic = byId('microphone')
const messages = byId('scope').dataset

function attachMicrophone({reset, clear, prepare}) {
  let current = null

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
    reset()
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
    clear()
    try {
      // Both requests start inside the original user gesture, including on Safari.
      const context = session.context = new Audio()
      session.limit = setTimeout(() => { if (current === session) stop(messages.timeout) }, 30000)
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
      analyzer.fftSize = 8192
      analyzer.smoothingTimeConstant = 0.55
      session.input = context.createMediaStreamSource(session.stream)
      session.input.connect(analyzer) // No speaker connection.
      const read = prepare(analyzer, context.sampleRate)
      clearTimeout(session.limit)
      session.limit = setTimeout(() => { if (current === session) stop(messages.finished) }, 60000)
      byId('mode').textContent = messages.live
      const end = performance.now() + 60000
      session.poll = setInterval(() => {
        if (current !== session) return
        if (document.hidden || performance.now() >= end) return stop(messages.finished)
        if (context.state !== 'running') return stop(messages.interrupted)
        try {
          const text = read()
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
  document.addEventListener('visibilitychange', () => { if (document.hidden) stop() })
  window.addEventListener('pagehide', () => stop())
  mic.disabled = false
}
