import Foundation

struct StoredReading: Identifiable, Equatable {
    let reading: MeasurementRecord
    let cloud: Bool
    var id: UUID { reading.id }
}

struct LibrarySnapshot {
    var items: [StoredReading] = []
    var cloudAvailable = false
    var downloading = false
    var unreadable = 0
}

/// One immutable file per reading. Devices creating records offline never replace
/// one another's journal. iCloud Drive manages transport and deletions.
actor HistoryFiles {
    static let containerID = "iCloud.io.github.renaesop.noiselab"
    private let manager = FileManager.default
    private let localRoot: URL?
    private let testCloud: URL?

    init(local: URL? = nil, testCloud: URL? = nil) {
        localRoot = local
        self.testCloud = testCloud
    }

    private func directory(cloud: Bool) throws -> URL? {
        var folder: URL
        if cloud {
            if localRoot != nil {
                guard let testCloud else { return nil }
                folder = testCloud
            } else {
                guard manager.ubiquityIdentityToken != nil,
                      let root = manager.url(forUbiquityContainerIdentifier: Self.containerID) else { return nil }
                folder = root.appendingPathComponent("Data/NoiseLab", isDirectory: true)
            }
        } else if let localRoot { folder = localRoot }
        else {
            folder = try manager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                     appropriateFor: nil, create: true).appendingPathComponent("NoiseLab/History", isDirectory: true)
        }
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        if !cloud {
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
        }
        return folder
    }

    private func access<T>(_ url: URL, write: NSFileCoordinator.WritingOptions? = nil,
                           body: (URL) throws -> T) throws -> T {
        let coordinator = NSFileCoordinator()
        var error: NSError?
        var result: Result<T, Error>?
        if let write {
            coordinator.coordinate(writingItemAt: url, options: write, error: &error) { location in
                result = Result { try body(location) }
            }
        } else {
            coordinator.coordinate(readingItemAt: url, options: [], error: &error) { location in
                result = Result { try body(location) }
            }
        }
        if let error { throw error }
        guard let result else { throw CocoaError(.fileReadUnknown) }
        return try result.get()
    }

    @discardableResult
    func save(_ reading: MeasurementRecord, cloud: Bool, allowFallback: Bool = true) throws -> Bool {
        guard reading.valid else { throw CocoaError(.fileWriteUnknown) }
        let data = try JSONEncoder().encode(reading)
        let fileName = reading.id.uuidString + ".nlreading"
        if cloud {
            do {
                guard let folder = try directory(cloud: true) else { throw CocoaError(.fileNoSuchFile) }
                try access(folder.appendingPathComponent(fileName), write: .forReplacing) {
                    try data.write(to: $0, options: .atomic)
                }
                return true
            } catch {
                if !allowFallback { throw error }
            }
        }
        guard let local = try directory(cloud: false) else { throw CocoaError(.fileNoSuchFile) }
        try data.write(to: local.appendingPathComponent(fileName), options: .atomic)
        return false
    }

    func remove(_ item: StoredReading) throws {
        guard let path = try directory(cloud: item.cloud) else { throw CocoaError(.fileNoSuchFile) }
        let url = path.appendingPathComponent(item.id.uuidString + ".nlreading")
        try access(url, write: .forDeleting) { try manager.removeItem(at: $0) }
    }

    func moveToCloud(_ item: StoredReading) throws {
        guard !item.cloud else { return }
        try save(item.reading, cloud: true, allowFallback: false)
        try remove(item)
    }

    func load(cloud: Bool) throws -> LibrarySnapshot {
        var result = LibrarySnapshot()
        var byID: [UUID: StoredReading] = [:]
        for inCloud in (cloud ? [false, true] : [false]) {
            let paths: [URL]
            do {
                guard let folder = try directory(cloud: inCloud) else { continue }
                paths = try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                if inCloud { result.cloudAvailable = true }
            } catch {
                if inCloud { continue }
                throw error
            }
            for path in paths {
                if inCloud && path.lastPathComponent.hasSuffix(".nlreading.icloud") {
                    let item = path.deletingLastPathComponent()
                        .appendingPathComponent(String(path.deletingPathExtension().lastPathComponent.dropFirst()))
                    try? manager.startDownloadingUbiquitousItem(at: item)
                    result.downloading = true
                    continue
                }
                guard path.pathExtension == "nlreading",
                      let id = UUID(uuidString: path.deletingPathExtension().lastPathComponent) else { continue }
                do {
                    if inCloud, try path.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
                        .ubiquitousItemDownloadingStatus == .notDownloaded {
                        try manager.startDownloadingUbiquitousItem(at: path)
                        result.downloading = true
                        continue
                    }
                    let record = try access(path) { url in
                        let attrs = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                        guard attrs.isRegularFile == true, (attrs.fileSize ?? 0) <= 16_384 else {
                            throw CocoaError(.fileReadCorruptFile)
                        }
                        return try JSONDecoder().decode(MeasurementRecord.self, from: Data(contentsOf: url))
                    }
                    guard record.valid, record.id == id else { throw CocoaError(.fileReadCorruptFile) }
                    byID[id] = StoredReading(reading: record, cloud: inCloud)
                } catch { result.unreadable += 1 }
            }
        }
        result.items = byID.values.sorted { $0.reading.date > $1.reading.date }
        return result
    }
}
