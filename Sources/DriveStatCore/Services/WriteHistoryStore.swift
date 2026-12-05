import Foundation

/// Records cumulative bytes written over calendar time so DriveStat can compute
/// true real-world daily write rates (especially important on Apple Silicon NVMe,
/// where SMART Power-On Hours pauses during sleep and idle states).
public protocol WriteHistoryTracking: Sendable {
    /// Records an observation for `disk` and returns the calendar-observed GB/day
    /// once at least `minimumObservationInterval` (default 24 hours) has elapsed.
    func recordAndComputeDailyGigabytes(
        for disk: DiskDescriptor,
        bytesWritten: Double,
        at date: Date
    ) -> Double?
}

/// Lightweight JSON-backed baseline store persisted in Application Support.
public final class FileWriteHistoryStore: WriteHistoryTracking, @unchecked Sendable {
    private struct BaselineRecord: Codable {
        let firstSeenDate: Date
        let firstBytesWritten: Double
    }

    private let fileURL: URL
    private let minimumElapsedSeconds: TimeInterval
    private let lock = NSLock()

    public init(
        fileURL: URL? = nil,
        minimumElapsedSeconds: TimeInterval = 24 * 60 * 60
    ) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.fileURL = appSupport
                .appendingPathComponent("DriveStat", isDirectory: true)
                .appendingPathComponent("write-history.json", isDirectory: false)
        }
        self.minimumElapsedSeconds = minimumElapsedSeconds
    }

    public func recordAndComputeDailyGigabytes(
        for disk: DiskDescriptor,
        bytesWritten: Double,
        at date: Date
    ) -> Double? {
        guard bytesWritten.isFinite, bytesWritten >= 0 else { return nil }

        let key = Self.storageKey(for: disk)

        lock.lock()
        defer { lock.unlock() }

        var records = loadRecords()

        if let baseline = records[key],
           bytesWritten >= baseline.firstBytesWritten,
           date >= baseline.firstSeenDate {
            let elapsed = date.timeIntervalSince(baseline.firstSeenDate)
            guard elapsed >= minimumElapsedSeconds else {
                return nil
            }
            let deltaBytes = bytesWritten - baseline.firstBytesWritten
            guard deltaBytes > 0 else { return nil }
            let elapsedDays = elapsed / 86_400.0
            let deltaGB = deltaBytes / 1_000_000_000.0
            return deltaGB / elapsedDays
        }

        // First sighting (or counter reset / clock change): persist new baseline.
        records[key] = BaselineRecord(firstSeenDate: date, firstBytesWritten: bytesWritten)
        saveRecords(records)
        return nil
    }

    private static func storageKey(for disk: DiskDescriptor) -> String {
        if let serial = disk.serialNumber?.trimmingCharacters(in: .whitespacesAndNewlines),
           !serial.isEmpty {
            return "serial:\(serial)"
        }
        return "bsd:\(disk.id):\(disk.modelName)"
    }

    private func loadRecords() -> [String: BaselineRecord] {
        guard let data = try? Data(contentsOf: fileURL) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([String: BaselineRecord].self, from: data)) ?? [:]
    }

    private func saveRecords(_ records: [String: BaselineRecord]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(records) else { return }
        let directory = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}
