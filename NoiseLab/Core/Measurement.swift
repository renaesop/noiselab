import Foundation

struct Level {
    var flat = 0.0
    var weighted = 0.0
    var clipped = false
    func db(_ a: Bool) -> Double { decibels(a ? weighted : flat) }
}

struct LevelRise {
    let increaseDB: Double
    let peakDBFS: Double
}

/// A nominal sensitivity only affects presentation. Never store it as a
/// calibration or use it to drive classification or the speaker controller.
enum LevelScale: Equatable {
    case estimated
    case digital
    case calibrated(offset: Double)

    // Generic .measurement starting point, not an Apple or device calibration.
    // See https://earlimit.whtsky.me/support/ and the limitations in README.
    static let nominalOffset = 120.0

    init(calibration: Double?, digital: Bool) {
        if let calibration { self = .calibrated(offset: calibration) }
        else { self = digital ? .digital : .estimated }
    }

    func value(_ dbfs: Double) -> Double {
        switch self {
        case .estimated: return dbfs + Self.nominalOffset
        case .digital: return dbfs
        case .calibrated(let offset): return dbfs + offset
        }
    }

    func unit(weighted: Bool) -> String {
        switch self {
        case .estimated: return weighted ? L("dB(A) · 未校准") : L("dB SPL · 未校准")
        case .digital: return weighted ? "dBFS · A" : "dBFS"
        case .calibrated: return weighted ? L("dB(A) 估算") : L("dB SPL 估算")
        }
    }

    // Do not imply sub-decibel precision with an unverified microphone.
    func formatted(_ level: Double) -> String {
        if self == .estimated { return level > 0 ? String(format: "≈%.0f", level) : "—" }
        return String(format: "%.1f", level).replacingOccurrences(of: "-", with: "−")
    }

    func description(for level: Double) -> String {
        switch level.rounded() {
        case ..<30: return L("很安静 · 可能受底噪影响")
        case ..<45: return L("安静")
        case ..<55: return L("较安静")
        case ..<70: return L("接近日常交谈")
        case ..<85: return L("有些嘈杂")
        default: return L("很响")
        }
    }
}

struct Meter {
    private(set) var latest = Spectrum()
    private(set) var average = Level()
    private(set) var highest = Level()
    private(set) var history: [Level] = []
    private(set) var duration = 0.0
    private(set) var interval = 0.0
    private(set) var current = Level()
    private(set) var bandEnergy = [0.0, 0.0, 0.0]
    private(set) var dominantAtPeak = 0.0
    private(set) var sourceHits: [String: Int] = [:]
    private var uninterruptedFrames = 0

    mutating func update(_ spectrum: Spectrum, interval: Double, include: Bool) {
        latest = spectrum
        self.interval = interval
        current = Level(flat: spectrum.power, weighted: spectrum.weightedPower, clipped: spectrum.clipped)
        guard include else {
            uninterruptedFrames = 0
            return
        }
        uninterruptedFrames += 1
        duration += interval
        let mix = interval / duration
        average.flat += (current.flat - average.flat) * mix
        average.weighted += (current.weighted - average.weighted) * mix
        if current.flat > highest.flat { dominantAtPeak = spectrum.dominant }
        highest.clipped = highest.clipped || current.clipped
        for i in 0..<3 { bandEnergy[i] += spectrum.fractions[i] * current.flat * interval }
        highest.flat = max(highest.flat, current.flat)
        highest.weighted = max(highest.weighted, current.weighted)
        history.append(current)
        if history.count > Int(30 / interval) { history.removeFirst() }
    }

    // Display only. Compare each recent frame with the median of the preceding
    // second. Keep the largest rise visible for two seconds without smoothing
    // the live reading or changing any saved statistics.
    func recentRise(weighted: Bool) -> LevelRise? {
        guard interval > 0 else { return nil }
        let baselineCount = Int(ceil(1 / interval))
        let holdCount = Int(ceil(2 / interval))
        var frames = history.suffix(min(uninterruptedFrames, baselineCount + holdCount))
        if let lastClip = frames.lastIndex(where: { $0.clipped }) {
            frames = frames.suffix(from: lastClip + 1)
        }
        guard frames.count > baselineCount else { return nil }
        let levels = frames.map { $0.db(weighted) }
        var best: LevelRise?
        for i in baselineCount..<levels.count {
            let prior = levels[(i - baselineCount)..<i].sorted()
            let reference = (prior[(baselineCount - 1) / 2] + prior[baselineCount / 2]) / 2
            let increase = levels[i] - reference
            // Digital silence has no measurable reference level.
            guard prior[(baselineCount - 1) / 2] > -120, increase >= 6,
                  increase > (best?.increaseDB ?? 0) else { continue }
            best = LevelRise(increaseDB: increase, peakDBFS: levels[i])
        }
        return best
    }

    // Count the strongest plausible label once per classification window.
    // These counts are separate from acoustic band energy.
    mutating func noteSource(_ identifier: String, confidence: Double) {
        guard confidence >= 0.30, !identifier.isEmpty, identifier != "silence" else { return }
        sourceHits[identifier, default: 0] += 1
    }

    /// Match three seconds of steady, unweighted input to a colocated reference.
    func calibrationOffset(referenceDB: Double) -> Double? {
        guard interval > 0, (30...110).contains(referenceDB) else { return nil }
        let count = Int(ceil(3 / interval))
        guard uninterruptedFrames >= count, history.count >= count else { return nil }
        let tail = history.suffix(count)
        let values = tail.map { $0.db(false) }
        guard let low = values.min(), let high = values.max(), low > -85, high - low < 2,
              !tail.contains(where: { $0.clipped }) else { return nil }
        return referenceDB - decibels(tail.reduce(0) { $0 + $1.flat } / Double(count))
    }
}

struct Movement {
    var acceleration: Double
    var rotation: Double
    var disturbed: Bool { acceleration > 0.055 || rotation > 0.25 }
}
