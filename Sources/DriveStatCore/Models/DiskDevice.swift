import Foundation

/// Distinguishes built-in storage from externally attached drives.
public enum DiskConnectionKind: String, Sendable, Hashable, CaseIterable {
    case `internal`
    case external
}

/// Static hardware & OS metadata for a discovered physical disk.
public struct DiskDescriptor: Identifiable, Sendable, Hashable {
    /// Stable identifier (typically the BSD whole-disk name, e.g. "disk0").
    public let id: String
    /// Device node path, e.g. "/dev/disk0".
    public let bsdPath: String
    /// Friendly display name (e.g. primary mounted volume name or media name).
    public let displayName: String
    /// Manufacturer / hardware model string (e.g. "APPLE SSD AP1024Z").
    public let modelName: String
    /// Optional drive serial number.
    public let serialNumber: String?
    /// Optional firmware revision string.
    public let firmwareRevision: String?
    /// Physical drive capacity in bytes (decimal / base-10 storage convention).
    public let capacityBytes: UInt64
    /// Physical interconnect / bus protocol (e.g. "Apple Fabric NVMe", "Thunderbolt NVMe", "USB").
    public let busProtocol: String
    /// Whether the disk is internal or external.
    public let connectionKind: DiskConnectionKind
    /// Primary mount point if mounted, e.g. "/" or "/Volumes/Scratch".
    public let mountPoint: String?
    /// Whether the drive reports solid-state storage.
    public let isSolidState: Bool

    public init(
        id: String,
        bsdPath: String,
        displayName: String,
        modelName: String,
        serialNumber: String? = nil,
        firmwareRevision: String? = nil,
        capacityBytes: UInt64,
        busProtocol: String,
        connectionKind: DiskConnectionKind,
        mountPoint: String? = nil,
        isSolidState: Bool = true
    ) {
        self.id = id
        self.bsdPath = bsdPath
        self.displayName = displayName
        self.modelName = modelName
        self.serialNumber = serialNumber
        self.firmwareRevision = firmwareRevision
        self.capacityBytes = capacityBytes
        self.busProtocol = busProtocol
        self.connectionKind = connectionKind
        self.mountPoint = mountPoint
        self.isSolidState = isSolidState
    }

    /// Capacity formatted in base-10 storage units (e.g. "1.0 TB", "512 GB").
    public var formattedCapacity: String {
        let terabytes = Double(capacityBytes) / 1_000_000_000_000
        if terabytes >= 1.0 {
            return String(format: "%.1f TB", terabytes)
        }
        let gigabytes = Double(capacityBytes) / 1_000_000_000
        return String(format: "%.0f GB", gigabytes)
    }

    /// Capacity in decimal terabytes (1 TB = 10^12 bytes).
    public var capacityTerabytes: Double {
        Double(capacityBytes) / 1_000_000_000_000
    }

    /// Hardware model string with consistent capacity units (normalizing e.g. `2000GB` → `2TB`).
    public var formattedModelName: String {
        Self.normalizeCapacityUnits(in: modelName)
    }

    private static let largeGBCapacityRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"\b(\d{4,})\s*GB\b"#,
        options: [.caseInsensitive]
    )

    /// Converts `>= 1000GB` capacity tokens in model names (such as `2000GB` or `4000 GB`)
    /// into consistent `TB` units (`2TB`, `4TB`, `1.5TB`).
    static func normalizeCapacityUnits(in name: String) -> String {
        guard let regex = largeGBCapacityRegex else { return name }
        let range = NSRange(name.startIndex..<name.endIndex, in: name)
        let matches = regex.matches(in: name, range: range)
        guard !matches.isEmpty else { return name }

        var result = name
        for match in matches.reversed() {
            guard let fullRange = Range(match.range, in: result),
                  let valueRange = Range(match.range(at: 1), in: result),
                  let gb = Int(result[valueRange]),
                  gb >= 1000,
                  gb % 100 == 0 else {
                continue
            }
            let replacement: String
            if gb % 1000 == 0 {
                replacement = "\(gb / 1000)TB"
            } else {
                replacement = String(format: "%.1fTB", Double(gb) / 1000.0)
            }
            result.replaceSubrange(fullRange, with: replacement)
        }
        return result
    }

    /// Apple Silicon / Apple ANS NVMe controllers (`Apple Fabric` and `APPLE SSD AP...`)
    /// pause SMART Power-On Hours during sleep and idle low-power states, so POH reflects
    /// active controller hours rather than wall-clock age. Pre-T2 Intel `APPLE SSD SM/SD/TS`
    /// drives report continuous power-on hours normally.
    public var hasActiveOnlyPowerOnHours: Bool {
        busProtocol.localizedCaseInsensitiveContains("Apple Fabric")
            || modelName.uppercased().contains("APPLE SSD AP")
    }
}

/// Complete point-in-time health snapshot for a single physical disk.
public struct DiskSnapshot: Identifiable, Sendable, Hashable {
    public var id: String { descriptor.id }
    public let descriptor: DiskDescriptor
    public let telemetry: SMARTTelemetry?
    public let lifespan: LifespanEstimate?
    public let status: DiskHealthStatus

    public init(
        descriptor: DiskDescriptor,
        telemetry: SMARTTelemetry?,
        lifespan: LifespanEstimate?,
        status: DiskHealthStatus
    ) {
        self.descriptor = descriptor
        self.telemetry = telemetry
        self.lifespan = lifespan
        self.status = status
    }
}
