import Foundation

extension Checks {
    enum SourceEvent {
        case steady, fade, vanishAtEnd, interrupt
    }

    // Pass the actual render callback's PCM through a sample delay and into the
    // real FFT analyzer. No AVAudioSession, microphone or speaker is opened.
    static func acousticLoop(rate: Double, delayMS: Int, event: SourceEvent,
                             frequency: Double = 183.23) -> Interference {
        let analyzer = SpectrumAnalyzer(rate: rate)
        let renderer = ToneRenderer(rate: rate)
        var lab = Interference()
        var delay = [Float](repeating: 0, count: Int(Double(delayMS) * rate / 1000))
        var position = 0
        var frames = 0
        var renderedPeak: Float = 0
        var endedWithSilence = false
        var output = [Float](repeating: 0, count: 512)

        while position < Int(rate * 11) {
            renderer.render(&output, count: 512)
            let peak = output.map(abs).max() ?? 0
            renderedPeak = max(renderedPeak, peak)
            if lab.stage == .finished {
                endedWithSilence = peak == 0
                break
            }

            delay.append(contentsOf: output)
            var input = Array(delay.prefix(512))
            delay.removeFirst(512)
            var gain = 0.007
            if event == .fade && lab.elapsed >= 3.2 { gain *= 0.5 }
            if event == .vanishAtEnd && lab.stage == .recheck { gain = 0 }
            for index in input.indices {
                let t = Double(position + index) / rate
                let phase = 2 * Double.pi * frequency * t
                let ambient = gain * cos(phase + 0.28) + 0.0005 * sin(phase * 2)
                let noise = 0.00003 * sin(phase * 1.031) + 0.00008 * sin(phase * 11)
                input[index] = 0.85 * input[index] + Float(ambient + noise)
            }
            position += input.count
            analyzer.consume(input) { spectrum in
                frames += 1
                if frames == 20 {
                    lab.begin(with: spectrum)
                } else if lab.active {
                    let amplitude = analyzer.amplitude(at: lab.target)
                    lab.tick(amplitude, spectrum: spectrum, dt: analyzer.interval)
                    if event == .interrupt, let delta = lab.changeDB, delta < -1 {
                        lab.stop("Interrupted")
                    }
                }
                renderer.submit(lab.command)
            }
        }
        precondition(renderedPeak > 0 && renderedPeak <= Float(Interference.maxGain) + 1e-7)
        precondition(endedWithSilence && lab.stage == .finished && lab.command.hz == 0)
        return lab
    }

    static func acousticTests() {
        for rate in [44_100.0, 48_000.0] {
            let reference = acousticLoop(rate: rate, delayMS: 50, event: .steady, frequency: 180)
            check(reference.verified && abs(reference.target - 180) < 0.01 && (reference.changeDB ?? 0) < -12,
                  "180 Hz virtual reference at \(Int(rate)) Hz locks, controls and rechecks")
            for delay in [10, 35, 75, 100] {
                let result = acousticLoop(rate: rate, delayMS: delay, event: .steady)
                check(result.verified && (result.changeDB ?? 0) < -12 && result.elapsed <= 8,
                      "PCM round trip, \(Int(rate)) Hz, \(delay) ms delay, silent baseline confirmed")
            }
        }
        for event in [SourceEvent.fade, .vanishAtEnd, .interrupt] {
            let result = acousticLoop(rate: 48000, delayMS: 75, event: event)
            check(!result.verified && result.changeDB == nil,
                  "withdraw provisional reduction after \(event)")
        }
    }
}
