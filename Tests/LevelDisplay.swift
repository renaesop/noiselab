import Foundation

extension Checks {
    static func levelDisplayTests() {
        var meter = Meter()
        func push(_ flat: Double, _ weighted: Double, clipped: Bool = false, include: Bool = true) {
            var s = Spectrum()
            s.power = flat
            s.weightedPower = weighted
            s.peak = clipped ? 1 : 0.1
            meter.update(s, interval: 0.1, include: include)
        }
        func reading(_ level: Level, weighted: Bool = false, digital: Bool = false,
                     calibration: Double? = nil) -> Double {
            LevelScale(calibration: calibration, digital: digital).value(level.db(weighted))
        }
        let estimate = LevelScale(calibration: nil, digital: false)
        push(0, 0)
        check(estimate.formatted(reading(meter.current)) == "—", "digital silence is not a room at zero dB")
        push(1e-10, 1e-10)
        check(estimate.formatted(reading(meter.current, weighted: true)) == "≈20" &&
              estimate.description(for: 20).contains("底噪"), "quiet estimate warns about microphone self-noise")
        check(estimate.formatted(59.7) == "≈60" && estimate.description(for: 60).contains("交谈"),
              "round nominal levels and give an everyday reference")
        meter = Meter()
        for _ in 0..<11 { push(1e-6, 1e-7) }
        check(reading(meter.current) == 60 && meter.recentRise(weighted: false) == nil,
              "−60 dBFS has a fixed nominal reference independent of the session")
        push(1e-3, 1e-5)
        check(abs(reading(meter.current) - 90) < 1e-8 && abs(reading(meter.current, weighted: true) - 70) < 1e-8,
              "unweighted and A-weighted estimates use their own powers")
        check(abs(reading(meter.current, digital: true) + 30) < 1e-8 &&
              abs(reading(meter.current, digital: true, calibration: 95) - 65) < 1e-8,
              "reference overrides the nominal offset without double counting")
        for _ in 0..<19 { push(1e-6, 1e-7) }
        check(reading(meter.current) == 60 && abs((meter.recentRise(weighted: false)?.increaseDB ?? 0) - 30) < 1e-8 &&
              abs((meter.recentRise(weighted: true)?.increaseDB ?? 0) - 20) < 1e-8,
              "rise remains visible for 2 seconds while the live value drops back")
        push(1e-6, 1e-7)
        check(meter.recentRise(weighted: false) == nil, "old rise clears after 2 seconds")
        push(1e-7, 1e-8)
        check(reading(meter.highest) == 90 && reading(meter.current) == 50,
              "quieter surroundings do not move the peak or change the reference")
        var record = MeasurementRecord(meter: meter, calibration: nil)!
        check(abs(record.peak(weighted: false, digital: true) + 30) < 1e-8 && record.calibration == nil,
              "nominal sensitivity never becomes a stored calibration")
        check(record.peak(weighted: false, digital: false) == reading(meter.highest) &&
              record.mean(weighted: true, digital: false) == reading(meter.average, weighted: true),
              "history uses the same peak and A-weighted energy average as the meter")
        record.place = PlaceCell(latitude: 0, longitude: 0, accuracy: 10)
        let spot = NoiseSpot.ranked([record], calibrated: false, weighted: true)[0]
        check(abs(estimate.value(spot.meanDB) - reading(meter.average, weighted: true)) < 1e-8,
              "hotspot conversion matches a single saved measurement")
        push(1e-10, 1e-11, include: false)
        push(1e-3, 1e-5)
        check(meter.recentRise(weighted: false) == nil && reading(meter.current) == 90,
              "experimental output cannot set a transient marker")
        for _ in 0..<12 { push(1e-7, 1e-8) }
        push(3e-7, 2e-8)
        check(meter.recentRise(weighted: false) == nil, "small background fluctuations stay unmarked")
        push(1, 1, clipped: true)
        check(meter.recentRise(weighted: false) == nil, "clipped frames cannot set a rise marker")
        meter = Meter()
        push(1e-3, 1e-5)
        check(reading(meter.current) == 90 && meter.recentRise(weighted: false) == nil,
              "new sessions keep the nominal scale and discard the marker")

        // A known digital 1 kHz reference verifies the conversion, not the phone's acoustic sensitivity.
        for rate in [44_100.0, 48_000.0] {
            var reference = Meter()
            let analyzer = SpectrumAnalyzer(rate: rate)
            analyzer.consume(tone(1_000, rate: rate, amplitude: sqrt(2) * 0.01, seconds: 4)) {
                reference.update($0, interval: analyzer.interval, include: true)
            }
            let offset = reference.calibrationOffset(referenceDB: 74)
            check(abs((offset ?? 0) - 114) < 0.01, "1 kHz calibration at \(Int(rate)) Hz")
            for expected in [20.0, 40, 60, 80, 100] {
                let amplitude = sqrt(2) * pow(10, (expected - 114) / 20)
                let frame = analyze(tone(1_000, rate: rate, amplitude: amplitude), rate: rate)
                let actual = LevelScale(calibration: offset, digital: false).value(decibels(frame.weightedPower))
                check(abs(actual - expected) < 0.02, "synthetic \(Int(expected)) dB(A) at \(Int(rate)) Hz")
            }
        }

        // Same five-millisecond knock at four positions relative to FFT hops.
        for rate in [44_100.0, 48_000.0] {
            for shift in [0, 1024, 2048, 3072] {
                func knock(_ strength: Double) -> Double {
                    let start = 20 * SpectrumAnalyzer.hop + shift
                    let width = Int(rate * 0.005)
                    let samples: [Float] = (0..<(start + Int(rate * 0.5))).map { i in
                        var sample = sqrt(2.0) * 0.001 * sin(2 * .pi * 1000 * Double(i) / rate)
                        if (start..<(start + width)).contains(i) {
                            sample += strength * sin(2 * .pi * 1700 * Double(i - start) / rate)
                        }
                        return Float(sample)
                    }
                    let analyzer = SpectrumAnalyzer(rate: rate)
                    var m = Meter()
                    analyzer.consume(samples) { m.update($0, interval: analyzer.interval, include: true) }
                    return m.recentRise(weighted: false)?.increaseDB ?? .nan
                }
                let soft = knock(0.1), loud = knock(0.2)
                check(soft > 6 && abs(loud - soft - 6.0206) < 0.15,
                      "5 ms knock at \(Int(rate)) Hz, shift \(shift): \(String(format: "%.2f", soft)) to \(String(format: "%.2f", loud)) dB")
            }
        }
    }
}
