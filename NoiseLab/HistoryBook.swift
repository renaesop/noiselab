import Foundation
import CoreLocation
import SwiftUI

@MainActor
private final class AreaRequest: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var pending: CheckedContinuation<PlaceCell?, Never>?
    private var fetching = false
    private var timeout: Task<Void, Never>?

    func read() async -> PlaceCell? {
        await withCheckedContinuation { continuation in
            pending = continuation
            manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
            manager.delegate = self
            timeout = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
                self?.finish(nil)
            }
            if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
            else { locationManagerDidChangeAuthorization(manager) }
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard pending != nil else { return }
        if manager.authorizationStatus == .notDetermined { return }
        if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
            finish(nil)
        } else if !fetching {
            fetching = true
            manager.requestLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let fix = locations.last, abs(fix.timestamp.timeIntervalSinceNow) < 60 else {
            finish(nil)
            return
        }
        finish(PlaceCell(latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude,
                         accuracy: fix.horizontalAccuracy))
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { finish(nil) }
    func finish(_ area: PlaceCell?) {
        timeout?.cancel()
        timeout = nil
        manager.delegate = nil
        pending?.resume(returning: area)
        pending = nil
    }
}

@MainActor
final class HistoryBook: ObservableObject {
    @Published private(set) var snapshot = LibrarySnapshot()
    @Published private(set) var saving = false
    @Published private(set) var notice: String?
    @Published var problem: String?
    @Published var attachArea = UserDefaults.standard.bool(forKey: "history.useArea") {
        didSet {
            UserDefaults.standard.set(attachArea, forKey: "history.useArea")
            if !attachArea { location?.finish(nil) }
        }
    }
    @Published var useCloud = UserDefaults.standard.bool(forKey: "history.useCloud") {
        didSet {
            UserDefaults.standard.set(useCloud, forKey: "history.useCloud")
            configureCloud()
        }
    }

    private let files = HistoryFiles()
    private var location: AreaRequest?
    private var query: NSMetadataQuery?
    private var observers: [NSObjectProtocol] = []
    private var revision = 0
    private var hide: Task<Void, Never>?
    private(set) var preview = false

    func open() {
        #if DEBUG && targetEnvironment(simulator)
        if ["history", "hotspots"].contains(UserDefaults.standard.string(forKey: "DemoPage") ?? "") {
            preview = true
            loadPreview()
            return
        }
        #endif
        configureCloud()
    }

    private func configureCloud() {
        guard !preview else { return }
        query?.stop()
        query = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        snapshot.items.removeAll(where: \.cloud)
        snapshot.cloudAvailable = false
        if useCloud {
            let query = NSMetadataQuery()
            self.query = query
            query.searchScopes = [NSMetadataQueryUbiquitousDataScope]
            query.predicate = NSPredicate(format: "%K ENDSWITH %@", NSMetadataItemFSNameKey, ".nlreading")
            query.notificationBatchingInterval = 1
            for name in [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: query, queue: .main) {
                    [weak self] _ in Task { @MainActor in self?.reload() }
                })
            }
            observers.append(NotificationCenter.default.addObserver(forName: .NSUbiquityIdentityDidChange,
                                                                     object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.useCloud = false }
            })
            query.start()
        }
        reload()
    }

    func reload() {
        guard !preview else { return }
        revision += 1
        let token = revision
        Task {
            do {
                let latest = try await files.load(cloud: useCloud)
                if revision == token { snapshot = latest }
            } catch { problem = L("无法读取历史记录") }
        }
    }

    func save(meter: Meter, calibration: Double?) {
        guard !saving, !preview, var record = MeasurementRecord(meter: meter, calibration: calibration) else { return }
        saving = true
        hide?.cancel()
        notice = attachArea ? L("正在获取大致地点…") : L("保存中…")
        let requestCloud = useCloud
        let requestArea = attachArea
        Task {
            if requestArea {
                let request = AreaRequest()
                location = request
                record.place = await request.read()
                location = nil
                if !attachArea { record.place = nil }
            }
            let cloud = requestCloud && useCloud
            do {
                let storedInCloud = try await files.save(record, cloud: cloud)
                var info = storedInCloud ? L("已保存到 iCloud 云盘") : L("已保存在本机")
                if cloud && !storedInCloud { info = L("iCloud 暂不可用，已保存在本机") }
                if requestArea && record.place == nil { info += L("，未附地点") }
                notice = info
                reload()
            } catch {
                notice = nil
                problem = L("保存失败，请检查存储空间")
            }
            saving = false
            hide = Task { [weak self = self] in
                do { try await Task.sleep(for: .seconds(4)) } catch { return }
                self?.notice = nil
            }
        }
    }

    func remove(_ item: StoredReading) {
        guard !preview else { return }
        Task {
            do { try await files.remove(item); reload() }
            catch { problem = L("删除失败，请刷新后重试") }
        }
    }

    func move(_ item: StoredReading) {
        guard !preview, useCloud, !item.cloud else { return }
        Task {
            do { try await files.moveToCloud(item); reload() }
            catch { problem = L("未能移入 iCloud，本机记录仍保留") }
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    private func loadPreview() {
        for i in 0..<4 {
            let power = pow(10.0, -3.1 - 0.43 * Double(i))
            var meter = Meter()
            var frame = Spectrum()
            frame.power = power
            frame.weightedPower = power * 0.5
            frame.fractions = i % 2 == 0 ? [0.61,0.32,0.07] : [0.26,0.58,0.16]
            frame.dominant = i % 2 == 0 ? 180 : 780
            meter.update(frame, interval: 31 + Double(i), include: true)
            var item = MeasurementRecord(meter: meter, calibration: nil, at: Date().addingTimeInterval(Double(-i * 3600)))!
            let x = [0,1,2,0][i]
            item.place = PlaceCell(latitude: 37.769 + Double(x) * 0.002,
                                   longitude: -122.47 + Double(x) * 0.007, accuracy: 80)
            snapshot.items.append(StoredReading(reading: item, cloud: false))
        }
    }
    #endif
}
