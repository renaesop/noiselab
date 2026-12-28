import Foundation

@main
struct Checks {
    static var passed = 0
    static func check(_ ok: Bool, _ name: String) {
        guard ok else { print("FAIL   " + name); exit(1) }
        print("PASS   " + name)
        passed += 1
    }

    static func tone(_ hz: Double, rate: Double = 48_000, amplitude: Double = 0.2,
                     seconds: Double = 2) -> [Float] {
        (0..<Int(rate * seconds)).map { Float(amplitude * cos(2 * .pi * hz * Double($0) / rate)) }
    }

    static func analyze(_ input: [Float], rate: Double = 48_000) -> Spectrum {
        let analyzer = SpectrumAnalyzer(rate: rate)
        var last = Spectrum()
        var index = 0
        while index < input.count {
            let end = min(index + 735, input.count)
            analyzer.consume(Array(input[index..<end])) { last = $0 }
            index = end
        }
        return last
    }

    static func spectrum() {
        for rate in [44_100.0, 48_000.0] {
            let single = analyze(tone(182.73, rate: rate), rate: rate)
            check(abs(decibels(single.power) + 16.9897) < 0.03, "RMS, off-bin tone at \(rate) Hz")
            check(abs(single.dominant - 182.73) < 0.15, "Hann peak interpolation")
            check(abs((single.lockedHz ?? 0) - 182.73) < 0.005, "phase-based frequency lock")
            check(single.fractions[0] > 0.99, "low band energy")
        }
        let high = analyze(tone(5600))
        check(high.fractions[2] > 0.99 && high.toneFraction > 0.95, "high band tone")
        let mixed = analyze(zip(tone(120), tone(1100, amplitude: 0.1)).map(+))
        check(abs(mixed.fractions[0] - 0.8) < 0.01 && abs(mixed.fractions[1] - 0.2) < 0.01,
              "4:1 power split for 2:1 amplitudes")
        let silence = analyze(Array(repeating: 0, count: 100_000))
        check(silence.power == 0 && silence.bars.allSatisfy(\.isFinite) && silence.lockedHz == nil, "silence floor")
        let clipped = analyze(tone(180, amplitude: 1.2))
        check(clipped.clipped && clipped.lockedHz == nil, "clipping disarms lab")
        let oneK = analyze(tone(1000))
        check(abs(decibels(oneK.weightedPower / oneK.power)) < 0.05, "A-weighting at 1 kHz")
        let low = analyze(tone(100))
        check(abs(decibels(low.weightedPower / low.power) + 19.1) < 0.15, "A-weighting at 100 Hz")
        let chirp = (0..<96000).map { index -> Float in
            let t = Double(index) / 48000
            return Float(0.1 * sin(2 * Double.pi * (110 + 14 * t) * t))
        }
        check(analyze(chirp).lockedHz == nil, "reject gliding tones")
    }

    static func meter() {
        var meter = Meter()
        var signal = Spectrum()
        signal.power = 0.01
        meter.update(signal, interval: 0.1, include: true)
        check(meter.calibrationOffset(referenceDB: 74) == nil, "reject short calibration")
        signal.power = 0.0001
        meter.update(signal, interval: 0.1, include: true)
        check(abs(meter.average.db(false) - decibels(0.00505)) < 0.01, "average power before logarithm")
        for _ in 0..<29 { meter.update(signal, interval: 0.1, include: true) }
        check(abs((meter.calibrationOffset(referenceDB: 74) ?? 0) - 114) < 0.01, "reference calibration")
        let before = meter.average
        signal.power = 1
        meter.update(signal, interval: 0.1, include: false)
        check(meter.average.flat == before.flat && meter.highest.flat == 0.01, "exclude experiment from statistics")
        check(meter.calibrationOffset(referenceDB: 74) == nil, "stale pre-experiment samples cannot calibrate")
        for _ in 0..<29 { meter.update(signal, interval: 0.1, include: true) }
        check(meter.calibrationOffset(referenceDB: 74) == nil, "require three fresh seconds after a test")
        signal.power = 0.0001
        meter.update(signal, interval: 0.1, include: true)
        check(meter.calibrationOffset(referenceDB: 74) == nil, "reject unstable calibration")
        check(Movement(acceleration: 0.07, rotation: 0).disturbed &&
              Movement(acceleration: 0, rotation: 0.3).disturbed, "acceleration or rotation trips motion gate")
    }

    static func runRoom(_ path: Phasor, flip: Bool = false, drift: Bool = false,
                        interruptAt: Interference.Stage? = nil) -> Interference {
        let analyzer = SpectrumAnalyzer(rate: Simulation.rate)
        var room = Simulation()
        room.room = path
        var lab = Interference()
        var last = Spectrum()
        for _ in 0..<21 { analyzer.consume(room.chunk()) { last = $0 } }
        lab.begin(with: last)
        for _ in 0..<110 where lab.active {
            if flip && lab.stage == .control { room.room = path * -1 }
            if drift && lab.stage == .verify { room.frequency = 190 }
            analyzer.consume(room.chunk(lab.command)) {
                let amplitude = analyzer.amplitude(at: lab.target)
                lab.tick(amplitude, spectrum: $0, dt: analyzer.interval)
                if lab.stage == interruptAt { lab.stop("Interrupted") }
            }
            if lab.command.vector.magnitude > Interference.maxGain + 1e-9 { fatalError("uncapped gain") }
        }
        return lab
    }

    static func interference() {
        for angle in [0.0, 0.6, 1.7, 3.14, 4.5] {
            let lab = runRoom(Phasor(x: cos(angle), y: sin(angle)))
            let change = lab.changeDB ?? 0
            check(change < -12 && lab.verified && lab.elapsed <= 8 && !lab.active && lab.command.hz == 0,
                  "virtual room phase \(angle), final target delta \(String(format: "%.1f", change)) dB, auto-stop")
        }
        let noResponse = runRoom(Phasor())
        check(noResponse.message.contains("响应") && !noResponse.active, "abort when probe has no effect")
        let reverse = runRoom(Phasor(x: 1), flip: true)
        check(reverse.message.contains("变响") && reverse.command.vector.power == 0, "abort on constructive interference")
        check(runRoom(Phasor(x: 1), drift: true).message.contains("漂移"), "abort on source drift")
        for stage in [Interference.Stage.baseline, .probe, .verify, .control, .recheck] {
            var trial = runRoom(Phasor(x: 1), interruptAt: stage)
            let signal = analyze(tone(180))
            trial.tick(Phasor(x: 0.01), spectrum: signal, dt: 0.1)
            check(trial.message == "Interrupted" && !trial.active && !trial.verified &&
                  trial.changeDB == nil && trial.command.hz == 0 && trial.command.vector.power == 0,
                  "interrupt \(stage) disarms, discards provisional results and ignores late frames")
        }
        var lab = Interference()
        lab.begin(with: Spectrum())
        check(!lab.active && lab.command.hz == 0, "missing frequency lock cannot arm speaker")
        let reference = analyze(tone(180))
        lab.begin(with: reference)
        lab.tick(Phasor(x: 0.2), spectrum: reference, dt: Interference.timeout)
        check(!lab.active && !lab.verified && lab.command.hz == 0, "timeout stops a stalled baseline")
        lab.begin(with: reference)
        lab.tick(Phasor(x: .nan), spectrum: reference, dt: 0.1)
        check(!lab.active && lab.command.hz == 0, "reject invalid phase measurements")
        lab.begin(with: analyze(tone(800)))
        check(!lab.active, "reject out-of-range tone")
        lab.begin(with: analyze(tone(180)))
        lab.tick(Phasor(), spectrum: analyze(tone(180, amplitude: 1.1)), dt: 0.1)
        check(!lab.active && lab.command.hz == 0, "abort on overload")

        let renderer = ToneRenderer(rate: Simulation.rate)
        renderer.submit(ToneCommand(hz: 180, vector: Phasor(x: 12, y: 40)))
        var samples = Array(repeating: Float.zero, count: 24_000)
        renderer.render(&samples, count: 24_000)
        let peak = samples.map(abs).max() ?? 1
        check(peak <= 0.015001 && peak > 0.014, "independent output limiter")
        check(samples.suffix(4800).allSatisfy { $0 == 0 }, "400 ms render watchdog")
        let valid = ToneCommand(hz: 180, vector: Phasor(x: 0.004))
        renderer.submit(valid)
        renderer.render(&samples, count: 512)
        check(samples.prefix(512).allSatisfy { $0 == 0 }, "late control updates cannot restart expired output")
        renderer.submit(ToneCommand())
        for _ in 0..<80 {
            renderer.submit(valid)
            renderer.render(&samples, count: 4800)
            precondition(samples.prefix(4800).contains { $0 != 0 })
        }
        renderer.submit(valid)
        renderer.render(&samples, count: 4800)
        check(samples.prefix(4800).allSatisfy { $0 == 0 }, "independent eight-second render limit")
        renderer.submit(ToneCommand(hz: 800, vector: Phasor(x: 1)))
        renderer.render(&samples, count: 24_000)
        check(samples.allSatisfy { $0 == 0 }, "renderer rejects invalid frequencies")
    }

    static func main() async throws {
        spectrum()
        meter()
        levelDisplayTests()
        interference()
        acousticTests()
        try soundLabelTests()
        try await historyTests()
        print("\n\(passed) checks passed.")
    }
}
