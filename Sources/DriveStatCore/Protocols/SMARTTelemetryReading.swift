import Foundation

/// Reads SMART health telemetry for a specific physical disk.
///
/// Multiple readers (e.g. native IOKit NVMe, IOKit ATA, or a future external
/// SAT USB or custom SMART backend) can conform to this protocol and be
/// composed cleanly inside `DiskHealthService`.
public protocol SMARTTelemetryReading: Sendable {
    /// Human-readable identifier for diagnostics (e.g. "IOKit NVMe/ATA").
    var name: String { get }

    /// Returns telemetry if this reader supports the given disk, or `nil` if unsupported.
    func readTelemetry(for disk: DiskDescriptor) async -> SMARTTelemetry?
}
