import Foundation

/// Deterministic mock discovery + telemetry provider for SwiftUI Previews and UI testing.
public struct MockDiskProvider: DiskDiscovering, SMARTTelemetryReading, Sendable {
    public let name = "Mock Provider"

    public init() {}

    public func discoverDisks() async throws -> [DiskDescriptor] {
        Self.sampleDescriptors
    }

    public func readTelemetry(for disk: DiskDescriptor) async -> SMARTTelemetry? {
        Self.sampleTelemetry[disk.id]
    }

    /// Convenience factory returning a ready-to-use `DiskHealthService` backed by mock data.
    public static func makeService() -> DiskHealthService {
        let provider = MockDiskProvider()
        return DiskHealthService(discovery: provider, telemetryReaders: [provider])
    }

    /// Synchronous preview snapshots for SwiftUI `#Preview` blocks.
    public static var previewSnapshots: [DiskSnapshot] {
        let estimator = LifespanEstimator()
        return sampleDescriptors.map { descriptor in
            let telemetry = sampleTelemetry[descriptor.id]
            return DiskSnapshot(
                descriptor: descriptor,
                telemetry: telemetry,
                lifespan: estimator.estimate(for: descriptor, telemetry: telemetry),
                status: DiskHealthStatus.evaluate(from: telemetry)
            )
        }
    }

    public static let sampleDescriptors: [DiskDescriptor] = [
        DiskDescriptor(
            id: "disk0",
            bsdPath: "/dev/disk0",
            displayName: "Macintosh HD",
            modelName: "APPLE SSD AP1024Z",
            serialNumber: "C02X9012ABCD",
            firmwareRevision: "387.140.1",
            capacityBytes: 1_000_000_000_000,
            busProtocol: "Apple Fabric NVMe",
            connectionKind: .internal,
            mountPoint: "/",
            isSolidState: true
        ),
        DiskDescriptor(
            id: "disk4",
            bsdPath: "/dev/disk4",
            displayName: "Scratch NVMe",
            modelName: "WD_BLACK SN850X 2TB",
            serialNumber: "23418A800123",
            firmwareRevision: "620361WD",
            capacityBytes: 2_000_000_000_000,
            busProtocol: "Thunderbolt 4 • NVMe PCIe",
            connectionKind: .external,
            mountPoint: "/Volumes/Scratch",
            isSolidState: true
        ),
        DiskDescriptor(
            id: "disk5",
            bsdPath: "/dev/disk5",
            displayName: "Video Cache",
            modelName: "Samsung SSD 980 PRO 1TB",
            serialNumber: "S5GXNX0R123456",
            firmwareRevision: "5B2QGXA7",
            capacityBytes: 1_000_000_000_000,
            busProtocol: "USB4 • NVMe PCIe",
            connectionKind: .external,
            mountPoint: "/Volumes/VideoCache",
            isSolidState: true
        ),
        DiskDescriptor(
            id: "disk6",
            bsdPath: "/dev/disk6",
            displayName: "Time Machine",
            modelName: "Crucial X9 Pro 2TB",
            serialNumber: "2348E8899012",
            firmwareRevision: "M3CR045",
            capacityBytes: 2_000_000_000_000,
            busProtocol: "USB 3.2 Gen 2",
            connectionKind: .external,
            mountPoint: "/Volumes/Backups",
            isSolidState: true
        ),
        DiskDescriptor(
            id: "disk7",
            bsdPath: "/dev/disk7",
            displayName: "Render Scratch",
            modelName: "Crucial P3 Plus 1TB",
            serialNumber: "2240E6719042",
            firmwareRevision: "P9CR40A",
            capacityBytes: 1_000_000_000_000,
            busProtocol: "Thunderbolt 3 • NVMe PCIe",
            connectionKind: .external,
            mountPoint: "/Volumes/RenderScratch",
            isSolidState: true
        )
    ]

    public static let sampleTelemetry: [String: SMARTTelemetry] = [
        "disk0": SMARTTelemetry(
            transport: .nvme,
            percentageUsed: 3,
            availableSparePercent: 100,
            bytesWritten: SMARTTelemetry.bytesFromNVMeDataUnits(low: 48_437_500),
            bytesRead: 41_300_000_000_000,
            temperatureCelsius: 37,
            powerOnHours: 10_584,
            powerCycles: 412,
            mediaErrors: 0,
            unsafeShutdowns: 8,
            criticalWarning: 0
        ),
        "disk4": SMARTTelemetry(
            transport: .nvme,
            percentageUsed: 11,
            availableSparePercent: 100,
            bytesWritten: SMARTTelemetry.bytesFromNVMeDataUnits(low: 278_515_625),
            bytesRead: 218_400_000_000_000,
            temperatureCelsius: 44,
            powerOnHours: 7_320,
            powerCycles: 194,
            mediaErrors: 0,
            unsafeShutdowns: 3,
            criticalWarning: 0
        ),
        "disk5": SMARTTelemetry(
            transport: .nvme,
            percentageUsed: 82,
            availableSparePercent: 88,
            bytesWritten: SMARTTelemetry.bytesFromNVMeDataUnits(low: 961_718_750),
            bytesRead: 615_000_000_000_000,
            temperatureCelsius: 51,
            powerOnHours: 24_820,
            powerCycles: 865,
            mediaErrors: 0,
            unsafeShutdowns: 14,
            criticalWarning: 0
        ),
        "disk7": SMARTTelemetry(
            transport: .nvme,
            percentageUsed: 255,
            availableSparePercent: 12,
            bytesWritten: SMARTTelemetry.bytesFromNVMeDataUnits(low: 1_757_812_500),
            bytesRead: 1_240_000_000_000_000,
            temperatureCelsius: 58,
            powerOnHours: 31_200,
            powerCycles: 1_120,
            mediaErrors: 4,
            unsafeShutdowns: 27,
            criticalWarning: 0x04
        )
    ]
}
