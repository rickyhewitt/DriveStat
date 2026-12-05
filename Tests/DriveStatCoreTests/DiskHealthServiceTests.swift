import XCTest
@testable import DriveStatCore

final class DiskHealthServiceTests: XCTestCase {
    private struct StubReader: SMARTTelemetryReading {
        let name: String
        let supportedDiskID: String
        let telemetry: SMARTTelemetry

        func readTelemetry(for disk: DiskDescriptor) async -> SMARTTelemetry? {
            disk.id == supportedDiskID ? telemetry : nil
        }
    }

    func testServiceSortsInternalBeforeExternalAndFallbacksAcrossReaders() async throws {
        let provider = MockDiskProvider()
        let service = DiskHealthService(discovery: provider, telemetryReaders: [provider])

        let snapshots = try await service.loadSnapshots()
        XCTAssertEqual(snapshots.count, 5)
        XCTAssertEqual(snapshots.first?.descriptor.connectionKind, .internal)
        XCTAssertEqual(snapshots.first?.descriptor.id, "disk0")

        // USB mock drive has no SMART telemetry and evaluates to .unavailable
        let usbDisk = try XCTUnwrap(snapshots.first { $0.id == "disk6" })
        XCTAssertNil(usbDisk.telemetry)
        XCTAssertNil(usbDisk.lifespan)
        XCTAssertEqual(usbDisk.status, .unavailable)

        // Exceeded-TBW external mock drive evaluates to .critical with 0% remaining health
        let exceededDisk = try XCTUnwrap(snapshots.first { $0.id == "disk7" })
        XCTAssertEqual(exceededDisk.descriptor.connectionKind, .external)
        XCTAssertEqual(exceededDisk.status, .critical(remainingPercent: 0))
        let exceededLifespan = try XCTUnwrap(exceededDisk.lifespan)
        XCTAssertGreaterThan(exceededLifespan.currentTBW, exceededLifespan.estimatedRatedTBW)
    }

    func testReaderFallbackOrder() async throws {
        let provider = MockDiskProvider()
        let customTelemetry = SMARTTelemetry(transport: .ata, percentageUsed: 25)
        let usbReader = StubReader(name: "Custom USB SAT", supportedDiskID: "disk6", telemetry: customTelemetry)

        let service = DiskHealthService(
            discovery: provider,
            telemetryReaders: [provider, usbReader]
        )

        let snapshots = try await service.loadSnapshots()
        let usbDisk = try XCTUnwrap(snapshots.first { $0.id == "disk6" })
        XCTAssertEqual(usbDisk.telemetry?.transport, .ata)
        XCTAssertEqual(usbDisk.status, .good(remainingPercent: 75))
    }

    func testFormattedModelNameNormalizesLargeGBUnitsToTB() {
        func makeDescriptor(model: String) -> DiskDescriptor {
            DiskDescriptor(
                id: "disk1",
                bsdPath: "/dev/disk1",
                displayName: "Test",
                modelName: model,
                capacityBytes: 2_000_000_000_000,
                busProtocol: "PCIe NVMe",
                connectionKind: .external
            )
        }

        XCTAssertEqual(makeDescriptor(model: "WD_BLACK SN850X 2000GB").formattedModelName, "WD_BLACK SN850X 2TB")
        XCTAssertEqual(makeDescriptor(model: "WD_BLACK SN850X 4000 GB").formattedModelName, "WD_BLACK SN850X 4TB")
        XCTAssertEqual(makeDescriptor(model: "External NVMe 1500GB").formattedModelName, "External NVMe 1.5TB")
        XCTAssertEqual(makeDescriptor(model: "Crucial P3 Plus 500GB").formattedModelName, "Crucial P3 Plus 500GB")
        XCTAssertEqual(makeDescriptor(model: "APPLE SSD AP1024Z").formattedModelName, "APPLE SSD AP1024Z")
    }
}
