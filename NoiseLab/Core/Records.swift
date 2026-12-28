import Foundation

/// A grid index, never a raw GPS fix. Use fewer digits for reduced accuracy.
struct PlaceCell: Codable, Hashable, Identifiable {
    let north: Int
    let east: Int
    let scale: Int
    var id: String { "\(north):\(east):\(scale)" }
    var latitude: Double { Double(north) / Double(scale) }
    var longitude: Double { Double(east) / Double(scale) }
    var radius: Double { 80_000 / Double(scale) }
    var valid: Bool {
        [10, 100, 1000].contains(scale) && (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }

    init?(latitude: Double, longitude: Double, accuracy: Double) {
        guard (-90...90).contains(latitude), (-180...180).contains(longitude),
              (0...10_000).contains(accuracy) else { return nil }
        scale = accuracy <= 100 ? 1000 : (accuracy <= 1000 ? 100 : 10)
        north = Int((latitude * Double(scale)).rounded())
        east = Int((longitude * Double(scale)).rounded())
    }

    var coordinateText: String {
        let digits = scale == 1000 ? 3 : (scale == 100 ? 2 : 1)
        return String(format: "%.*f°, %.*f°", digits, latitude, digits, longitude)
    }
}

struct MeasurementRecord: Codable, Identifiable, Equatable {
    let id: UUID
    let date: Date
    let duration: Double
    let meanPower: Double
    let maxPower: Double
    let weightedMeanPower: Double
    let weightedMaxPower: Double
    let bandShare: [Double]
    let calibration: Double?
    let dominantAtPeak: Double
    let clipped: Bool
    let sourceHits: [String: Int]
    var place: PlaceCell?

    init?(meter: Meter, calibration: Double?, at date: Date = Date()) {
        guard meter.duration > 0 else { return nil }
        id = UUID()
        self.date = date
        duration = meter.duration
        meanPower = meter.average.flat
        weightedMeanPower = meter.average.weighted
        maxPower = meter.highest.flat
        weightedMaxPower = meter.highest.weighted
        dominantAtPeak = meter.dominantAtPeak
        clipped = meter.highest.clipped
        sourceHits = meter.sourceHits
        let sum = meter.bandEnergy.reduce(0, +)
        bandShare = meter.bandEnergy.map { sum > 0 ? $0 / sum : 0 }
        self.calibration = calibration
    }

    var valid: Bool {
        duration > 0 && duration < 31_536_000 && date.timeIntervalSince1970.isFinite &&
        sourceHits.count <= 512 && sourceHits.allSatisfy { $0.key.count <= 96 && (1...100_000_000).contains($0.value) } &&
        [meanPower, maxPower, weightedMeanPower, weightedMaxPower, dominantAtPeak].allSatisfy { (0...1_000_000).contains($0) } &&
        bandShare.count == 3 && bandShare.allSatisfy { (0...1).contains($0) } &&
        (calibration.map { (-200...300).contains($0) } ?? true) && (place?.valid ?? true)
    }

    func scale(digital: Bool) -> LevelScale {
        LevelScale(calibration: calibration, digital: digital)
    }

    func mean(weighted: Bool, digital: Bool) -> Double {
        scale(digital: digital).value(decibels(weighted ? weightedMeanPower : meanPower))
    }
    func peak(weighted: Bool, digital: Bool) -> Double {
        scale(digital: digital).value(decibels(weighted ? weightedMaxPower : maxPower))
    }
}

/// A calibrated estimate and a relative digital level never share a scale.
/// Combine energies before converting to dB, weighting by measured seconds.
struct NoiseSpot: Identifiable {
    let place: PlaceCell
    let records: [MeasurementRecord]
    let meanDB: Double
    let bandShare: [Double]
    var id: String { place.id }

    var sourceHits: [String: Int] {
        records.reduce(into: [:]) { counts, record in
            counts.merge(record.sourceHits, uniquingKeysWith: +)
        }
    }

    static func ranked(_ input: [MeasurementRecord], calibrated: Bool, weighted: Bool) -> [Self] {
        let eligible = input.filter { $0.valid && $0.place != nil && ($0.calibration != nil) == calibrated }
        return Dictionary(grouping: eligible, by: { $0.place! }).map { place, items in
            var energy = 0.0, seconds = 0.0
            var bands = [0.0, 0.0, 0.0]
            for item in items {
                let scale = item.duration * pow(10, (item.calibration ?? 0) / 10)
                seconds += item.duration
                energy += (weighted ? item.weightedMeanPower : item.meanPower) * scale
                for i in 0..<3 { bands[i] += item.bandShare[i] * item.meanPower * scale }
            }
            let total = bands.reduce(0,+)
            return Self(place: place, records: items, meanDB: decibels(energy / seconds),
                        bandShare: bands.map { total > 0 ? $0 / total : 0 })
        }.sorted { $0.meanDB == $1.meanDB ? $0.id < $1.id : $0.meanDB > $1.meanDB }
    }
}

extension MeasurementRecord {
    /// Use absolute time. The device may be in another time zone when the user
    /// opens a record. Query one hour either side to include half-hour offsets.
    static func weatherWindow(at date: Date) -> DateInterval {
        DateInterval(start: date.addingTimeInterval(-3600), end: date.addingTimeInterval(3600))
    }
}
