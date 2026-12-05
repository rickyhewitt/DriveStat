import Foundation

/// High-level health classification derived from SMART wear and error counters.
public enum DiskHealthStatus: Sendable, Hashable {
    case good(remainingPercent: Int)
    case aging(remainingPercent: Int)
    case critical(remainingPercent: Int)
    case unavailable

    /// Coarse severity bucket mapped to semantic colors in the UI layer.
    public enum Severity: Sendable, Hashable {
        case healthy
        case warning
        case critical
        case unknown
    }

    public var severity: Severity {
        switch self {
        case .good:
            return .healthy
        case .aging:
            return .warning
        case .critical:
            return .critical
        case .unavailable:
            return .unknown
        }
    }

    /// Pill text displayed in the detail header (e.g. "Good • 97%").
    public var badgeLabel: String {
        switch self {
        case .good(let pct):
            return "Good • \(pct)%"
        case .aging(let pct):
            return "Aging • \(pct)%"
        case .critical(let pct):
            return "Replace Soon • \(pct)%"
        case .unavailable:
            return "No SMART"
        }
    }

    /// Compact percentage label displayed in the sidebar row (e.g. "97%" or "N/A").
    public var sidebarLabel: String {
        switch self {
        case .good(let pct), .aging(let pct), .critical(let pct):
            return "\(pct)%"
        case .unavailable:
            return "N/A"
        }
    }

    /// Evaluates drive status from telemetry using conservative SSD health thresholds.
    public static func evaluate(from telemetry: SMARTTelemetry?) -> DiskHealthStatus {
        guard let telemetry else {
            return .unavailable
        }

        let remaining = telemetry.remainingHealthPercent ?? 100
        let hasCriticalWarning = (telemetry.criticalWarning ?? 0) != 0
        let hasMediaErrors = (telemetry.mediaErrors ?? 0) > 0

        if hasCriticalWarning || remaining < 15 {
            return .critical(remainingPercent: remaining)
        }
        if hasMediaErrors || remaining < 50 {
            return .aging(remainingPercent: remaining)
        }
        return .good(remainingPercent: remaining)
    }
}
