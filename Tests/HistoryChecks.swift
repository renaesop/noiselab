import Foundation

extension Checks {
    static func historyTests() async throws {
        check([0.61, 0.32, 0.07].map(bandPercentage) == ["61.0%", "32.0%", "7.0%"] &&
              [0.0, 1.0].map(bandPercentage) == ["0.0%", "100.0%"],
              "live, saved and hotspot band labels convert fractions to percentages")
        check(MeasurementRecord(meter: Meter(), calibration: nil) == nil, "empty sessions do not create records")
        let cell = PlaceCell(latitude: 31.230416, longitude: 121.473705, accuracy: 30)!
        let nearby = PlaceCell(latitude: 31.230365, longitude: 121.473761, accuracy: 80)!
        let reduced = PlaceCell(latitude: 31.230416, longitude: 121.473705, accuracy: 5500)!
        check(cell == nearby && cell.scale == 1000 && cell.latitude == 31.230, "merge nearby fixes in an approximate cell")
        check(reduced.scale == 10 && reduced.longitude == 121.5, "coarsen reduced accuracy locations")
        check(PlaceCell(latitude: 91, longitude: 0, accuracy: 1) == nil &&
              PlaceCell(latitude: 31, longitude: .nan, accuracy: 3) == nil &&
              PlaceCell(latitude: 31, longitude: 35, accuracy: -1) == nil, "ignore invalid locations")

        var m = Meter(), s = Spectrum()
        s.power = 0.01
        s.weightedPower = 0.002
        s.fractions = [1, 0, 0]
        s.dominant = 150
        m.update(s, interval: 1, include: true)
        m.noteSource("mechanical_fan", confidence: 0.8)
        m.noteSource("unknown", confidence: 0.21)
        s.power = 0.5
        s.dominant = 180
        s.fractions = [0, 1, 0]
        m.update(s, interval: 0.5, include: false)
        let time = Date(timeIntervalSince1970: 1_800_001_234)
        var x = MeasurementRecord(meter: m, calibration: nil, at: time)!
        x.place = cell
        check(x.duration == 1 && x.dominantAtPeak == 150 && x.bandShare == [1,0,0],
              "interference does not pollute saved peak, duration or bands")
        check(x.sourceHits == ["mechanical_fan":1], "source hints count plausible classifications only")
        let raw = String(decoding: try JSONEncoder().encode(x), as: UTF8.self)
        check(!raw.contains("31.230416") && !raw.contains("121.473705") &&
              !raw.contains("audio") && !raw.contains("weather"), "no raw fix, recording or weather archive")
        let window = MeasurementRecord.weatherWindow(at: time)
        check(window.start == time.addingTimeInterval(-3600) && window.end == time.addingTimeInterval(3600),
              "weather interval anchored to measurement across time zones")

        s.power = 0.001
        s.weightedPower = 0.0008
        var m2 = Meter()
        m2.update(s, interval: 3, include: true)
        var y = MeasurementRecord(meter: m2, calibration: nil, at: time.addingTimeInterval(-300))!
        y.place = nearby
        var z = MeasurementRecord(meter: m2, calibration: 96)!
        z.place = cell
        let unlocated = MeasurementRecord(meter: m2, calibration: nil)!
        let inputs = [x,y,z,unlocated]
        let spots = NoiseSpot.ranked(inputs, calibrated: false, weighted: false)
        check(spots.count == 1 && spots[0].records.count == 2 && abs(spots[0].meanDB - decibels(0.013/4)) < 1e-6,
              "hotspots combine duration-weighted energy, excluding unlocated and unlike units")
        check(abs(spots[0].bandShare[0] - 10.0/13) < 1e-6 && spots[0].sourceHits == x.sourceHits,
              "hotspot bands use energy, source counts remain separate")
        let a = NoiseSpot.ranked(inputs, calibrated: false, weighted: true)[0]
        let calibrated = NoiseSpot.ranked(inputs, calibrated: true, weighted: false)[0]
        check(abs(a.meanDB - decibels(0.0044/4)) < 1e-6 && abs(calibrated.meanDB - 66) < 1e-6,
              "separate A-weighted relative and calibrated hotspot scales")

        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let local = root.appendingPathComponent("local")
        let cloud = root.appendingPathComponent("shared")
        let offline = HistoryFiles(local: local)
        let fallback = try await offline.save(x, cloud: true)
        let initial = try await offline.load(cloud: true)
        check(!fallback && !initial.cloudAvailable && initial.items.first?.reading == x,
              "iCloud unavailable, persist locally and reload")
        let first = HistoryFiles(local: local, testCloud: cloud)
        let second = HistoryFiles(local: root.appendingPathComponent("second"), testCloud: cloud)
        try await first.moveToCloud(initial.items[0])
        try await second.save(y, cloud: true)
        let combined = try await first.load(cloud: true)
        check(combined.items.map(\.reading) == [x,y] && combined.items.allSatisfy(\.cloud),
              "two file stores merge distinct records and maintain date order")
        let localOnly = try await first.load(cloud: false)
        check(localOnly.items.isEmpty, "moved file removed locally, disabled iCloud hides cloud records")
        try await second.remove(combined.items[0])
        try Data("{}".utf8).write(to: cloud.appendingPathComponent(UUID().uuidString + ".nlreading"))
        let refreshed = try await first.load(cloud: true)
        check(refreshed.items.map(\.reading) == [y] && refreshed.unreadable == 1,
              "coordinated deletion and damaged records leave other files intact")
    }
}
