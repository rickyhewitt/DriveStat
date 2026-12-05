import XCTest
@testable import DriveStatCore

final class DiskReportFormatterTests: XCTestCase {
    func testEmptySnapshotsWithoutHeader() {
        let report = DiskReportFormatter.format([])
        XCTAssertEqual(report, "No physical disks discovered.\n")
    }

    func testEmptySnapshotsWithTimestampHeader() {
        let utc = TimeZone(secondsFromGMT: 0)!
        let date = Date(timeIntervalSince1970: 1_764_945_450) // 2025-12-05 14:37:30 GMT

        let report = DiskReportFormatter.format([], generatedAt: date, timeZone: utc)
        XCTAssertEqual(
            report,
            """
            DriveStat Report
            Generated: 2025-12-05 14:37:30 GMT
            Drives:    0

            No physical disks discovered.

            """
        )
    }

    func testFormatsFullTelemetryAndSMARTUnavailableDrives() async throws {
        let snapshots = try await MockDiskProvider.makeService().loadSnapshots()
        let utc = TimeZone(secondsFromGMT: 0)!
        let date = Date(timeIntervalSince1970: 1_764_945_450)

        let report = DiskReportFormatter.format(snapshots, generatedAt: date, timeZone: utc)

        XCTAssertTrue(report.hasPrefix("DriveStat Report\nGenerated: 2025-12-05 14:37:30 GMT\nDrives:    5\n\n"))
        XCTAssertTrue(report.contains("=== Macintosh HD (/dev/disk0) ==="))
        XCTAssertTrue(report.contains("  Model:       APPLE SSD AP1024Z"))
        XCTAssertTrue(report.contains("    Unsafe Shutdowns: 8"))
        XCTAssertTrue(report.contains("    Active Write Rate: 2.3 GB/active hr (Apple Silicon POH)"))
        XCTAssertTrue(report.contains("=== Time Machine (/dev/disk6) ==="))
        XCTAssertTrue(report.contains("  SMART:       Unavailable"))
        XCTAssertTrue(report.contains("=== Render Scratch (/dev/disk7) ==="))
        XCTAssertTrue(report.contains("    Critical Warn:    0x4"))
        XCTAssertTrue(report.hasSuffix("\n"))
    }

    func testDumpFormatOmitsHeaderAndMatchesDriveBody() async throws {
        let snapshots = try await MockDiskProvider.makeService().loadSnapshots()
        let dumpReport = DiskReportFormatter.format(snapshots)
        let exportedReport = DiskReportFormatter.format(
            snapshots,
            generatedAt: Date(timeIntervalSince1970: 1_764_945_450),
            timeZone: TimeZone(secondsFromGMT: 0)!
        )

        XCTAssertFalse(dumpReport.contains("DriveStat Report"))
        XCTAssertTrue(dumpReport.hasPrefix("=== Macintosh HD (/dev/disk0) ==="))
        XCTAssertTrue(exportedReport.hasSuffix(dumpReport))
    }

    func testDefaultFilenameFormatting() {
        let utc = TimeZone(secondsFromGMT: 0)!
        let date = Date(timeIntervalSince1970: 1_764_945_450) // 2025-12-05 14:37:30 GMT

        XCTAssertEqual(
            DiskReportFormatter.defaultFilename(for: date, timeZone: utc),
            "DriveStat-Report-2025-12-05-143730.txt"
        )
    }
}
