import CIOKitSMART
import DriveStatCore
import Foundation

#if os(macOS)
/// Reads SMART telemetry on macOS using native IOKit NVMe & ATA SMART user clients.
public struct IOKitSMARTReader: SMARTTelemetryReading, Sendable {
    public let name = "IOKit NVMe & ATA SMART"

    public init() {}

    public func readTelemetry(for disk: DiskDescriptor) async -> SMARTTelemetry? {
        await Task.detached(priority: .userInitiated) {
            Self.readSynchronously(bsdName: disk.id)
        }.value
    }

    /// Queries IOKit synchronously on a background thread, trying NVMe SMART first and falling back to ATA/SATA.
    private static func readSynchronously(bsdName: String) -> SMARTTelemetry? {
        // 1. Prefer NVMe SMART (Apple Silicon, modern Intel Macs, Thunderbolt/USB4 NVMe)
        var nvmeResult = DSNVMeSMARTResult()
        if bsdName.withCString({ ds_read_nvme_smart_for_bsd_name($0, &nvmeResult) }),
           nvmeResult.valid {
            let bytesWritten = SMARTTelemetry.bytesFromNVMeDataUnits(
                low: nvmeResult.dataUnitsWrittenLow,
                high: nvmeResult.dataUnitsWrittenHigh
            )
            let bytesRead = SMARTTelemetry.bytesFromNVMeDataUnits(
                low: nvmeResult.dataUnitsReadLow,
                high: nvmeResult.dataUnitsReadHigh
            )
            return SMARTTelemetry(
                transport: .nvme,
                percentageUsed: Int(nvmeResult.percentageUsed),
                availableSparePercent: Int(nvmeResult.availableSpare),
                bytesWritten: bytesWritten,
                bytesRead: bytesRead,
                temperatureCelsius: nvmeResult.hasTemperature ? Int(nvmeResult.temperatureCelsius) : nil,
                powerOnHours: nvmeResult.powerOnHoursLow,
                powerCycles: nvmeResult.powerCyclesLow,
                mediaErrors: nvmeResult.mediaErrorsLow,
                unsafeShutdowns: nvmeResult.unsafeShutdownsLow,
                criticalWarning: nvmeResult.criticalWarning
            )
        }

        // 2. Fallback to SATA/ATA SMART (older internal SATA or SAT-bridged drives)
        var ataResult = DSATASMARTResult()
        if bsdName.withCString({ ds_read_ata_smart_for_bsd_name($0, &ataResult) }),
           ataResult.valid {
            let bytesWritten: Double? = ataResult.hasTotalLBAsWritten
                ? Double(ataResult.totalLBAsWritten) * 512.0
                : nil

            return SMARTTelemetry(
                transport: .ata,
                percentageUsed: ataResult.hasPercentageUsed ? Int(ataResult.percentageUsed) : nil,
                availableSparePercent: nil,
                bytesWritten: bytesWritten,
                bytesRead: nil,
                temperatureCelsius: ataResult.hasTemperature ? Int(ataResult.temperatureCelsius) : nil,
                powerOnHours: ataResult.hasPowerOnHours ? ataResult.powerOnHours : nil,
                powerCycles: ataResult.hasPowerCycles ? ataResult.powerCycles : nil,
                mediaErrors: ataResult.hasMediaErrors ? ataResult.mediaErrors : nil,
                unsafeShutdowns: nil,
                criticalWarning: nil
            )
        }

        return nil
    }
}

/// Convenience factory creating a live macOS `DiskHealthService`.
public enum IOKitDiskHealthServiceFactory {
    public static func makeLiveService() -> DiskHealthService {
        DiskHealthService(
            discovery: IOKitDiskDiscovery(),
            telemetryReaders: [IOKitSMARTReader()],
            writeHistoryTracker: FileWriteHistoryStore()
        )
    }
}
#endif
