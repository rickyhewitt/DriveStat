import XCTest
@testable import DriveStatCore

final class LifespanEstimatorTests: XCTestCase {
    private let estimator = LifespanEstimator()

    func testNVMeDataUnitsToTBWConversion() {
        // 1 NVMe data unit = 512,000 bytes -> 1,953,125 units == 1.000 TB (10^12 bytes)
        let bytes = SMARTTelemetry.bytesFromNVMeDataUnits(low: 1_953_125, high: 0)
        let telemetry = SMARTTelemetry(transport: .nvme, bytesWritten: bytes)
        XCTAssertEqual(telemetry.terabytesWritten ?? 0, 1.0, accuracy: 0.0001)
    }

    func testEstimateForKnownAppleSSD() throws {
        // Apple does not publish official TBW specs: at 3% wear and 24.8 TB written,
        // endurance is inferred directly from Apple's firmware wear counter (~827 TBW).
        let disk = MockDiskProvider.sampleDescriptors[0] // APPLE SSD AP1024Z, 1 TB
        let telemetry = try XCTUnwrap(MockDiskProvider.sampleTelemetry[disk.id])

        let estimate = try XCTUnwrap(estimator.estimate(for: disk, telemetry: telemetry))
        XCTAssertEqual(estimate.remainingHealthPercent, 97)
        XCTAssertEqual(estimate.estimatedRatedTBW, 827, accuracy: 1.0)
        XCTAssertEqual(estimate.enduranceSource, .inferredFromWear)
        XCTAssertEqual(estimate.currentTBW, 24.8, accuracy: 0.1)
        XCTAssertNotNil(estimate.averageDailyGigabytesWritten)
        XCTAssertGreaterThan(estimate.estimatedRemainingYears ?? 0, 15.0)
        XCTAssertEqual(estimate.formattedRemainingTime, "15+ yrs remaining")

        // Official manufacturer-rated SSD (WD_BLACK SN850X 2TB -> 1200 TBW rated)
        let wdDisk = MockDiskProvider.sampleDescriptors[1]
        let wdTelemetry = try XCTUnwrap(MockDiskProvider.sampleTelemetry[wdDisk.id])
        let wdEstimate = try XCTUnwrap(estimator.estimate(for: wdDisk, telemetry: wdTelemetry))
        XCTAssertEqual(wdEstimate.enduranceSource, .ratedDatabase)
        XCTAssertEqual(wdEstimate.estimatedRatedTBW, 1200, accuracy: 0.1)
    }

    func testBrandNewDriveHandlesZeroWearGracefully() throws {
        let disk = DiskDescriptor(
            id: "disk0",
            bsdPath: "/dev/disk0",
            displayName: "Macintosh HD",
            modelName: "APPLE SSD AP0512Z",
            capacityBytes: 512_000_000_000,
            busProtocol: "Apple Fabric NVMe",
            connectionKind: .internal
        )
        let telemetry = SMARTTelemetry(
            transport: .nvme,
            percentageUsed: 0,
            availableSparePercent: 100,
            bytesWritten: 250_000_000_000,
            powerOnHours: 10
        )

        let estimate = try XCTUnwrap(estimator.estimate(for: disk, telemetry: telemetry))
        XCTAssertEqual(estimate.remainingHealthPercent, 100)
        XCTAssertNil(estimate.averageDailyGigabytesWritten)
        XCTAssertEqual(estimate.formattedRemainingTime, "Collecting usage data")
    }

    func testInferredEnduranceForUnknownDriveModel() throws {
        let disk = DiskDescriptor(
            id: "disk2",
            bsdPath: "/dev/disk2",
            displayName: "Custom SSD",
            modelName: "ACME NVMe 1TB",
            capacityBytes: 1_000_000_000_000,
            busProtocol: "PCIe NVMe",
            connectionKind: .external
        )
        // 50 TB written at 10% wear -> infers ~500 TBW rated endurance
        let telemetry = SMARTTelemetry(
            transport: .nvme,
            percentageUsed: 10,
            bytesWritten: 50_000_000_000_000,
            powerOnHours: 2_400 // 100 days -> 500 GB/day
        )

        let estimate = try XCTUnwrap(estimator.estimate(for: disk, telemetry: telemetry))
        XCTAssertEqual(estimate.enduranceSource, .inferredFromWear)
        XCTAssertEqual(estimate.estimatedRatedTBW, 500, accuracy: 0.1)
        XCTAssertEqual(estimate.remainingTBW, 450, accuracy: 0.1)
        XCTAssertEqual(estimate.averageDailyGigabytesWritten ?? 0, 500, accuracy: 0.1)
    }

    func testHealthStatusClassification() {
        let healthy = SMARTTelemetry(transport: .nvme, percentageUsed: 12, mediaErrors: 0, criticalWarning: 0)
        XCTAssertEqual(DiskHealthStatus.evaluate(from: healthy), .good(remainingPercent: 88))

        let aging = SMARTTelemetry(transport: .nvme, percentageUsed: 82, mediaErrors: 0, criticalWarning: 0)
        XCTAssertEqual(DiskHealthStatus.evaluate(from: aging), .aging(remainingPercent: 18))

        let criticalWear = SMARTTelemetry(transport: .nvme, percentageUsed: 92, mediaErrors: 0, criticalWarning: 0)
        XCTAssertEqual(DiskHealthStatus.evaluate(from: criticalWear), .critical(remainingPercent: 8))

        let criticalFlag = SMARTTelemetry(transport: .nvme, percentageUsed: 5, mediaErrors: 0, criticalWarning: 1)
        XCTAssertEqual(DiskHealthStatus.evaluate(from: criticalFlag), .critical(remainingPercent: 95))

        XCTAssertEqual(DiskHealthStatus.evaluate(from: nil), .unavailable)
    }

    func testAppleSiliconActiveOnlyPowerOnHoursDoesNotSkewLifespan() throws {
        // Typical Apple Silicon reading: 34.57 TB written over 1,277 active POH
        // (POH pauses during sleep and idle states).
        let disk = DiskDescriptor(
            id: "disk0",
            bsdPath: "/dev/disk0",
            displayName: "Macintosh HD",
            modelName: "APPLE SSD AP0512R",
            capacityBytes: 500_277_792_768,
            busProtocol: "Apple Fabric NVMe",
            connectionKind: .internal
        )
        let telemetry = SMARTTelemetry(
            transport: .nvme,
            percentageUsed: 1,
            availableSparePercent: 100,
            bytesWritten: 34_570_000_000_000,
            powerOnHours: 1_277
        )

        XCTAssertTrue(disk.hasActiveOnlyPowerOnHours)
        let estimate = try XCTUnwrap(estimator.estimate(for: disk, telemetry: telemetry))
        XCTAssertEqual(estimate.enduranceSource, .capacityHeuristic)
        XCTAssertEqual(estimate.estimatedRatedTBW, 400, accuracy: 0.1)
        XCTAssertEqual(estimate.writeRateSource, .typicalWorkload)
        XCTAssertEqual(estimate.activeHourlyGigabytesWritten ?? 0, 27.07, accuracy: 0.1)
        XCTAssertEqual(
            estimate.averageDailyGigabytesWritten ?? 0,
            27.07 * LifespanEstimator.assumedActiveHoursPerDay,
            accuracy: 0.5
        )
        XCTAssertGreaterThan(estimate.estimatedRemainingYears ?? 0, 4.0)
        XCTAssertLessThan(estimate.estimatedRemainingYears ?? 0, 6.0)
    }

    func testProjectionStopsScaleToInternalAndExternalDisks() throws {
        // Internal Apple Silicon mock disk: 2.34 GB/active hr -> ~18.75 GB/day -> snaps to 20 GB/day
        let internalDisk = MockDiskProvider.sampleDescriptors[0]
        let internalTelemetry = try XCTUnwrap(MockDiskProvider.sampleTelemetry[internalDisk.id])
        let internalEstimate = try XCTUnwrap(estimator.estimate(for: internalDisk, telemetry: internalTelemetry))
        let internalDaily = try XCTUnwrap(internalEstimate.averageDailyGigabytesWritten)
        XCTAssertEqual(internalDaily, 18.75, accuracy: 0.1)

        let internalStops = LifespanEstimator.projectionStops(forBaselineDailyGB: internalDaily)
        let internalIndex = LifespanEstimator.nearestProjectionStopIndex(for: internalDaily, in: internalStops)
        XCTAssertEqual(internalStops[internalIndex], 20)
        XCTAssertGreaterThan(internalIndex, 0)
        XCTAssertLessThan(internalIndex, internalStops.count - 1)

        // External NVMe mock disk: ~467.5 GB/day -> snaps to 500 GB/day with room above and below
        let externalDisk = MockDiskProvider.sampleDescriptors[1]
        let externalTelemetry = try XCTUnwrap(MockDiskProvider.sampleTelemetry[externalDisk.id])
        let externalEstimate = try XCTUnwrap(estimator.estimate(for: externalDisk, telemetry: externalTelemetry))
        let externalDaily = try XCTUnwrap(externalEstimate.averageDailyGigabytesWritten)
        XCTAssertEqual(externalDaily, 467.5, accuracy: 0.5)

        let externalStops = LifespanEstimator.projectionStops(forBaselineDailyGB: externalDaily)
        let externalIndex = LifespanEstimator.nearestProjectionStopIndex(for: externalDaily, in: externalStops)
        XCTAssertEqual(externalStops[externalIndex], 500)
        XCTAssertGreaterThan(externalIndex, 0)
        XCTAssertLessThan(externalIndex, externalStops.count - 1)
    }

    func testObservedCalendarHistoryOverridesTypicalWorkloadOnAppleSilicon() throws {
        let disk = MockDiskProvider.sampleDescriptors[0]
        let telemetry = try XCTUnwrap(MockDiskProvider.sampleTelemetry[disk.id])

        let estimate = try XCTUnwrap(
            estimator.estimate(for: disk, telemetry: telemetry, observedDailyGigabytesWritten: 40.0)
        )
        XCTAssertEqual(estimate.writeRateSource, .observedHistory)
        XCTAssertEqual(estimate.averageDailyGigabytesWritten ?? 0, 40.0, accuracy: 0.01)
    }

    func testFileWriteHistoryStoreComputesCalendarDailyRateAfter24Hours() throws {
        let tempFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("drivestat-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempFile) }

        let store = FileWriteHistoryStore(fileURL: tempFile)
        let disk = MockDiskProvider.sampleDescriptors[0]
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        // Day 0 baseline -> nil
        XCTAssertNil(store.recordAndComputeDailyGigabytes(for: disk, bytesWritten: 34_000_000_000_000, at: t0))

        // 12 hours later -> still < 24h -> nil
        let t12h = t0.addingTimeInterval(12 * 3600)
        XCTAssertNil(store.recordAndComputeDailyGigabytes(for: disk, bytesWritten: 34_030_000_000_000, at: t12h))

        // 48 hours later (+120 GB written over 2 calendar days -> 60 GB/day)
        let t48h = t0.addingTimeInterval(48 * 3600)
        let rate = store.recordAndComputeDailyGigabytes(for: disk, bytesWritten: 34_120_000_000_000, at: t48h)
        XCTAssertEqual(rate ?? 0, 60.0, accuracy: 0.01)
    }

    func testLegacyIntelAppleSSDUsesContinuousPowerOnHours() throws {
        let disk = DiskDescriptor(
            id: "disk0",
            bsdPath: "/dev/disk0",
            displayName: "Macintosh HD",
            modelName: "APPLE SSD SM0512G",
            capacityBytes: 500_277_792_768,
            busProtocol: "PCIe NVMe",
            connectionKind: .internal
        )
        let telemetry = SMARTTelemetry(
            transport: .nvme,
            percentageUsed: 15,
            bytesWritten: 60_000_000_000_000,
            powerOnHours: 14_400 // 600 days -> 100 GB/day
        )

        XCTAssertFalse(disk.hasActiveOnlyPowerOnHours)
        let estimate = try XCTUnwrap(estimator.estimate(for: disk, telemetry: telemetry))
        XCTAssertEqual(estimate.writeRateSource, .powerOnHours)
        XCTAssertEqual(estimate.averageDailyGigabytesWritten ?? 0, 100.0, accuracy: 0.1)
    }

    func testExceededTBWExternalMockDrive() throws {
        let disk = try XCTUnwrap(MockDiskProvider.sampleDescriptors.first { $0.id == "disk7" })
        let telemetry = try XCTUnwrap(MockDiskProvider.sampleTelemetry[disk.id])

        XCTAssertEqual(disk.connectionKind, .external)
        let estimate = try XCTUnwrap(estimator.estimate(for: disk, telemetry: telemetry))
        XCTAssertEqual(estimate.enduranceSource, .ratedDatabase)
        XCTAssertEqual(estimate.estimatedRatedTBW, 220, accuracy: 0.1)
        XCTAssertEqual(estimate.currentTBW, 900.0, accuracy: 0.1)
        XCTAssertEqual(estimate.remainingTBW, 0.0, accuracy: 0.001)
        XCTAssertEqual(estimate.tbwProgressFraction, 1.0, accuracy: 0.001)
        XCTAssertEqual(estimate.remainingHealthPercent, 0)
        XCTAssertEqual(estimate.estimatedRemainingYears ?? -1, 0.0, accuracy: 0.001)
        XCTAssertEqual(estimate.formattedRemainingTime, "End of rated life")
        XCTAssertEqual(DiskHealthStatus.evaluate(from: telemetry), .critical(remainingPercent: 0))
    }
}
