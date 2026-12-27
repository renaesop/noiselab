import Foundation

struct Level {
    var flat = 0.0
    var weighted = 0.0
    var clipped = false
    func db(_ a: Bool) -> Double { decibels(a ? weighted : flat) }
}

struct Meter {
    private(set) var latest = Spectrum()
    private(set) var average = Level()
    private(set) var highest = Level()
    private(set) var history: [Level] = []
    private(set) var duration = 0.0
    private(set) var interval = 0.0
    private(set) var current = Level()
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
        highest.flat = max(highest.flat, current.flat)
        highest.weighted = max(highest.weighted, current.weighted)
        history.append(current)
        if history.count > Int(30 / interval) { history.removeFirst() }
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
