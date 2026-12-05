import Foundation

/// Underlying storage SMART protocol used to obtain telemetry.
public enum SMARTTransport: String, Sendable, Hashable {
    case nvme = "NVMe"
    case ata = "SATA / ATA"
}

/// Normalized SMART health metrics extracted from an NVMe or ATA/SATA drive.
public struct SMARTTelemetry: Sendable, Hashable {
    /// NVMe specification defines 1 data unit = 1,000 × 512 bytes = 512,000 bytes.
    public static let nvmeBytesPerDataUnit: Double = 512_000.0

    public let transport: SMARTTransport
    /// Percentage of rated endurance consumed (0–100+, may exceed 100 on heavily worn SSDs).
    public let percentageUsed: Int?
    /// Remaining spare NAND capacity (0–100%), retained for CLI diagnostics (`--dump`).
    public let availableSparePercent: Int?
    /// Total bytes written to the drive across its lifetime.
    public let bytesWritten: Double?
    /// Total bytes read from the drive across its lifetime, retained for CLI diagnostics (`--dump`).
    public let bytesRead: Double?
    /// Composite drive temperature in degrees Celsius.
    public let temperatureCelsius: Int?
    /// Cumulative power-on hours reported by firmware.
    public let powerOnHours: UInt64?
    /// Cumulative power cycles reported by firmware.
    public let powerCycles: UInt64?
    /// Unrecovered media and data integrity errors.
    public let mediaErrors: UInt64?
    /// Number of unexpected/unsafe power-loss shutdowns.
    public let unsafeShutdowns: UInt64?
    /// Raw NVMe critical warning bitmask (0 = normal).
    public let criticalWarning: UInt8?

    public init(
        transport: SMARTTransport,
        percentageUsed: Int? = nil,
        availableSparePercent: Int? = nil,
        bytesWritten: Double? = nil,
        bytesRead: Double? = nil,
        temperatureCelsius: Int? = nil,
        powerOnHours: UInt64? = nil,
        powerCycles: UInt64? = nil,
        mediaErrors: UInt64? = nil,
        unsafeShutdowns: UInt64? = nil,
        criticalWarning: UInt8? = nil
    ) {
        self.transport = transport
        self.percentageUsed = percentageUsed
        self.availableSparePercent = availableSparePercent
        self.bytesWritten = bytesWritten
        self.bytesRead = bytesRead
        self.temperatureCelsius = temperatureCelsius
        self.powerOnHours = powerOnHours
        self.powerCycles = powerCycles
        self.mediaErrors = mediaErrors
        self.unsafeShutdowns = unsafeShutdowns
        self.criticalWarning = criticalWarning
    }

    /// Remaining endurance percentage clamped to 0...100.
    public var remainingHealthPercent: Int? {
        guard let percentageUsed else { return nil }
        return max(0, min(100, 100 - percentageUsed))
    }

    /// Total Terabytes Written (decimal TB, 1 TB = 10^12 bytes — matches SSD TBW specs).
    public var terabytesWritten: Double? {
        guard let bytesWritten else { return nil }
        return bytesWritten / 1_000_000_000_000.0
    }

    /// Total Terabytes Read (decimal TB, 1 TB = 10^12 bytes).
    public var terabytesRead: Double? {
        guard let bytesRead else { return nil }
        return bytesRead / 1_000_000_000_000.0
    }

    /// Decodes a little-endian 128-bit NVMe data unit counter into bytes as `Double`.
    public static func bytesFromNVMeDataUnits(low: UInt64, high: UInt64 = 0) -> Double {
        let twoTo64 = 18_446_744_073_709_551_616.0
        let units = Double(low) + Double(high) * twoTo64
        return units * nvmeBytesPerDataUnit
    }
}
