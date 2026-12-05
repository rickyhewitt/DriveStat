import Foundation

/// Pure, stateless calculator for SSD TBW progress and estimated remaining lifespan.
public struct LifespanEstimator: Sendable {
    /// Typical macOS daily SSD write volume (GB/day) used as a fallback when no write rate
    /// can be calculated yet.
    public static let typicalMacDailyGigabytes: Double = 50.0

    /// Assumed active hours per calendar day used to convert Apple Silicon NVMe active-only
    /// Power-On Hours into an estimated daily write rate until >= 24 hours of real calendar
    /// write history is recorded.
    public static let assumedActiveHoursPerDay: Double = 8.0

    private let enduranceDatabase: EnduranceDatabase

    public init(enduranceDatabase: EnduranceDatabase = EnduranceDatabase()) {
        self.enduranceDatabase = enduranceDatabase
    }

    /// Computes a `LifespanEstimate` from a disk descriptor, its SMART telemetry,
    /// and an optional calendar-observed daily write rate (in GB/day).
    public func estimate(
        for disk: DiskDescriptor,
        telemetry: SMARTTelemetry?,
        observedDailyGigabytesWritten: Double? = nil
    ) -> LifespanEstimate? {
        guard let telemetry else { return nil }

        let pctUsed = max(0, telemetry.percentageUsed ?? 0)
        let remainingHealth = max(0, min(100, 100 - pctUsed))
        let currentTBW = max(0, telemetry.terabytesWritten ?? 0)
        let (ratedTBW, source) = enduranceDatabase.resolveRatedTBW(for: disk, telemetry: telemetry)

        let activeHourlyGB: Double?
        if let hours = telemetry.powerOnHours, hours > 0, currentTBW > 0 {
            activeHourlyGB = (currentTBW * 1_000.0) / Double(hours)
        } else {
            activeHourlyGB = nil
        }

        // Determine the most accurate daily write rate available:
        // 1. Real calendar-time observed rate (when >= 24h of DriveStat history exists).
        // 2. For Apple Silicon / Apple Fabric NVMe: POH pauses during sleep and idle states,
        //    so dividing by POH/24 overstates daily writes. Scale the drive's actual active
        //    hourly write rate by typical active hours/day until calendar history is collected.
        // 3. For standard NVMe / SATA drives: derive average daily writes from Power-On Hours.
        let avgDailyGB: Double?
        let rateSource: WriteRateSource

        if let observed = observedDailyGigabytesWritten, observed.isFinite, observed > 0 {
            avgDailyGB = observed
            rateSource = .observedHistory
        } else if disk.hasActiveOnlyPowerOnHours {
            if let hours = telemetry.powerOnHours, hours >= 24, let activeHourlyGB {
                avgDailyGB = activeHourlyGB * Self.assumedActiveHoursPerDay
                rateSource = .typicalWorkload
            } else {
                avgDailyGB = nil
                rateSource = .typicalWorkload
            }
        } else if let hours = telemetry.powerOnHours, hours >= 24, currentTBW > 0 {
            let days = Double(hours) / 24.0
            avgDailyGB = (currentTBW * 1_000.0) / days
            rateSource = .powerOnHours
        } else {
            avgDailyGB = nil
            rateSource = .powerOnHours
        }

        let remainingYears = projectRemainingYears(
            remainingTBW: max(0, ratedTBW - currentTBW),
            dailyGigabytesWritten: avgDailyGB
        )

        return LifespanEstimate(
            remainingHealthPercent: remainingHealth,
            percentageUsed: pctUsed,
            currentTBW: currentTBW,
            estimatedRatedTBW: ratedTBW,
            enduranceSource: source,
            averageDailyGigabytesWritten: avgDailyGB,
            writeRateSource: rateSource,
            activeHourlyGigabytesWritten: activeHourlyGB,
            estimatedRemainingYears: remainingYears
        )
    }

    /// Projects remaining years for a given remaining TBW budget and daily write rate (in GB/day).
    public func projectRemainingYears(
        remainingTBW: Double,
        dailyGigabytesWritten: Double?
    ) -> Double? {
        guard remainingTBW > 0 else { return 0 }
        guard let dailyGB = dailyGigabytesWritten, dailyGB > 0 else { return nil }
        let remainingDays = (remainingTBW * 1_000.0) / dailyGB
        return remainingDays / 365.25
    }

    /// Returns clean, rounded slider stops (in GB/day) scaled to a drive's baseline daily write rate
    /// so the default notch sits near the drive's actual average with room to project lighter or heavier use.
    public static func projectionStops(forBaselineDailyGB baseline: Double?) -> [Double] {
        let rate = max(1.0, baseline ?? typicalMacDailyGigabytes)

        switch rate {
        case ..<12:
            return [1, 2, 5, 10, 15, 20, 30, 50, 75, 100]
        case 12..<65:
            return [5, 10, 15, 20, 30, 40, 50, 75, 100, 150]
        case 65..<250:
            return [25, 50, 75, 100, 150, 200, 250, 300, 400, 500]
        case 250..<750:
            return [50, 100, 200, 300, 400, 500, 600, 750, 1000, 1500]
        default:
            let stepUnit: Double = rate >= 2_500 ? 250 : 100
            let multipliers: [Double] = [0.1, 0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0]
            var stops: [Double] = []
            for multiplier in multipliers {
                let rounded = max(stepUnit, ((rate * multiplier) / stepUnit).rounded() * stepUnit)
                if stops.last != rounded {
                    stops.append(rounded)
                }
            }
            return stops
        }
    }

    /// Returns the index of the stop closest to `dailyGB`.
    public static func nearestProjectionStopIndex(for dailyGB: Double, in stops: [Double]) -> Int {
        stops.enumerated().min { lhs, rhs in
            abs(lhs.element - dailyGB) < abs(rhs.element - dailyGB)
        }?.offset ?? 0
    }
}
