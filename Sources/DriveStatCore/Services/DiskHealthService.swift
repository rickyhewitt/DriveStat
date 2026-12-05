import Foundation

/// High-level coordinator that discovers physical disks, queries SMART readers,
/// and computes health & lifespan snapshots.
///
/// Designed around small protocols (`DiskDiscovering`, `SMARTTelemetryReading`)
/// so future backends or plugins can be composed without changing UI or core logic.
public struct DiskHealthService: Sendable {
    private let discovery: any DiskDiscovering
    private let telemetryReaders: [any SMARTTelemetryReading]
    private let lifespanEstimator: LifespanEstimator
    private let writeHistoryTracker: (any WriteHistoryTracking)?

    public init(
        discovery: any DiskDiscovering,
        telemetryReaders: [any SMARTTelemetryReading],
        lifespanEstimator: LifespanEstimator = LifespanEstimator(),
        writeHistoryTracker: (any WriteHistoryTracking)? = nil
    ) {
        self.discovery = discovery
        self.telemetryReaders = telemetryReaders
        self.lifespanEstimator = lifespanEstimator
        self.writeHistoryTracker = writeHistoryTracker
    }

    /// Scans all physical disks and returns sorted snapshots (Internal first, then External).
    public func loadSnapshots() async throws -> [DiskSnapshot] {
        let descriptors = try await discovery.discoverDisks()
        let timestamp = Date()

        var snapshots: [DiskSnapshot] = []
        snapshots.reserveCapacity(descriptors.count)

        for descriptor in descriptors {
            let telemetry = await readFirstAvailableTelemetry(for: descriptor)
            let observedDailyGB: Double?
            if let bytesWritten = telemetry?.bytesWritten, let writeHistoryTracker {
                observedDailyGB = writeHistoryTracker.recordAndComputeDailyGigabytes(
                    for: descriptor,
                    bytesWritten: bytesWritten,
                    at: timestamp
                )
            } else {
                observedDailyGB = nil
            }
            let lifespan = lifespanEstimator.estimate(
                for: descriptor,
                telemetry: telemetry,
                observedDailyGigabytesWritten: observedDailyGB
            )
            let status = DiskHealthStatus.evaluate(from: telemetry)

            snapshots.append(
                DiskSnapshot(
                    descriptor: descriptor,
                    telemetry: telemetry,
                    lifespan: lifespan,
                    status: status
                )
            )
        }

        return snapshots.sorted { lhs, rhs in
            if lhs.descriptor.connectionKind != rhs.descriptor.connectionKind {
                return lhs.descriptor.connectionKind == .internal
            }
            return lhs.descriptor.id.localizedStandardCompare(rhs.descriptor.id) == .orderedAscending
        }
    }

    private func readFirstAvailableTelemetry(for disk: DiskDescriptor) async -> SMARTTelemetry? {
        for reader in telemetryReaders {
            if let telemetry = await reader.readTelemetry(for: disk) {
                return telemetry
            }
        }
        return nil
    }
}
