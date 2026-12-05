import Foundation

/// Formats physical disk health snapshots into a plain-text diagnostic report
/// shared by both the `--dump` CLI flag and the GUI `File → Export Report…` action.
public enum DiskReportFormatter {
    /// Renders a human-readable plain-text report for the given disk snapshots.
    ///
    /// - Parameters:
    ///   - snapshots: Physical disk snapshots to include in the report.
    ///   - generatedAt: Optional timestamp to include in a top-level header (used for exported files;
    ///     omit for bare `--dump` CLI output).
    ///   - timeZone: Time zone used when formatting `generatedAt`.
    public static func format(
        _ snapshots: [DiskSnapshot],
        generatedAt: Date? = nil,
        timeZone: TimeZone = .current
    ) -> String {
        var lines: [String] = []

        if let generatedAt {
            lines.append("DriveStat Report")
            lines.append("Generated: \(formatTimestamp(generatedAt, timeZone: timeZone))")
            lines.append("Drives:    \(snapshots.count)")
            lines.append("")
        }

        if snapshots.isEmpty {
            lines.append("No physical disks discovered.")
            return lines.joined(separator: "\n") + "\n"
        }

        for (index, snapshot) in snapshots.enumerated() {
            if index > 0 {
                lines.append("")
            }

            let d = snapshot.descriptor
            lines.append("=== \(d.displayName) (\(d.bsdPath)) ===")
            lines.append("  Model:       \(d.formattedModelName)")
            lines.append("  Connection:  \(d.connectionKind.rawValue) | \(d.busProtocol)")
            lines.append("  Capacity:    \(d.formattedCapacity) (\(d.capacityBytes) bytes)")
            lines.append("  Solid State: \(d.isSolidState)")
            if let serial = d.serialNumber { lines.append("  Serial:      \(serial)") }
            if let fw = d.firmwareRevision { lines.append("  Firmware:    \(fw)") }
            if let mp = d.mountPoint { lines.append("  Mount Point: \(mp)") }
            lines.append("  Status:      \(snapshot.status.badgeLabel)")

            if let t = snapshot.telemetry {
                lines.append("  SMART (\(t.transport.rawValue.uppercased())):")
                if let used = t.percentageUsed { lines.append("    Percentage Used:  \(used)%") }
                if let spare = t.availableSparePercent { lines.append("    Available Spare:  \(spare)%") }
                if let tbw = t.terabytesWritten { lines.append(String(format: "    Data Written:     %.2f TB", tbw)) }
                if let tbr = t.terabytesRead { lines.append(String(format: "    Data Read:        %.2f TB", tbr)) }
                if let temp = t.temperatureCelsius { lines.append("    Temperature:      \(temp) °C") }
                if let poh = t.powerOnHours { lines.append("    Power-On Hours:   \(poh) h") }
                if let cycles = t.powerCycles { lines.append("    Power Cycles:     \(cycles)") }
                if let errs = t.mediaErrors { lines.append("    Media Errors:     \(errs)") }
                if let unsafe = t.unsafeShutdowns { lines.append("    Unsafe Shutdowns: \(unsafe)") }
                if let warn = t.criticalWarning { lines.append("    Critical Warn:    0x\(String(warn, radix: 16))") }
            } else {
                lines.append("  SMART:       Unavailable")
            }

            if let l = snapshot.lifespan {
                lines.append("  Lifespan Estimate:")
                lines.append("    Remaining Health:  \(l.remainingHealthPercent)%")
                lines.append(String(format: "    TBW Progress:      %.2f / %.0f TB (%@)", l.currentTBW, l.estimatedRatedTBW, l.enduranceSource.rawValue))
                if let hourly = l.activeHourlyGigabytesWritten, d.hasActiveOnlyPowerOnHours {
                    lines.append(String(format: "    Active Write Rate: %.1f GB/active hr (Apple Silicon POH)", hourly))
                }
                if let daily = l.averageDailyGigabytesWritten {
                    lines.append(String(format: "    Daily Write Rate:  %.1f GB/day (%@)", daily, l.writeRateSource.rawValue))
                }
                if let years = l.estimatedRemainingYears {
                    lines.append(String(format: "    Est. Remaining:    %@ (%.1f years)", l.formattedRemainingTime, years))
                } else {
                    lines.append("    Est. Remaining:    Insufficient data")
                }
            }
        }

        return lines.joined(separator: "\n") + "\n"
    }

    /// Generates a filesystem-safe default `.txt` filename for an exported report.
    public static func defaultFilename(
        for date: Date = Date(),
        timeZone: TimeZone = .current
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "DriveStat-Report-\(formatter.string(from: date)).txt"
    }

    private static func formatTimestamp(_ date: Date, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss zzz"
        return formatter.string(from: date)
    }
}
