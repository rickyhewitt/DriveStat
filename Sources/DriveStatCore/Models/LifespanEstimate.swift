import Foundation

/// Explains how the rated TBW endurance ceiling was determined.
public enum EnduranceSource: String, Sendable, Hashable {
    /// Matched against a published manufacturer TBW specification in `EnduranceDatabase`.
    case ratedDatabase = "rated"
    /// Derived from cumulative bytes written divided by firmware `percentageUsed`.
    case inferredFromWear = "inferred"
    /// Conservative capacity-based fallback when no rating or sufficient wear exists.
    case capacityHeuristic = "est."
}

/// Explains how the daily write rate used for lifespan projection was derived.
public enum WriteRateSource: String, Sendable, Hashable {
    /// Measured across >= 24 hours of real calendar time by DriveStat.
    case observedHistory = "observed"
    /// Derived from cumulative TBW divided by SMART Power-On Hours (standard continuous-POH drives).
    case powerOnHours = "avg"
    /// Estimated from active hourly writes × assumed active hours/day on Apple Silicon NVMe
    /// (whose POH pauses when idle) until >= 24 hours of real calendar write history is recorded.
    case typicalWorkload = "est."
}

/// Calculated TBW progress and estimated remaining lifespan for a drive.
public struct LifespanEstimate: Sendable, Hashable {
    public let remainingHealthPercent: Int
    public let percentageUsed: Int
    public let currentTBW: Double
    public let estimatedRatedTBW: Double
    public let enduranceSource: EnduranceSource
    public let averageDailyGigabytesWritten: Double?
    public let writeRateSource: WriteRateSource
    public let activeHourlyGigabytesWritten: Double?
    public let estimatedRemainingYears: Double?

    public init(
        remainingHealthPercent: Int,
        percentageUsed: Int,
        currentTBW: Double,
        estimatedRatedTBW: Double,
        enduranceSource: EnduranceSource,
        averageDailyGigabytesWritten: Double?,
        writeRateSource: WriteRateSource = .powerOnHours,
        activeHourlyGigabytesWritten: Double? = nil,
        estimatedRemainingYears: Double?
    ) {
        self.remainingHealthPercent = remainingHealthPercent
        self.percentageUsed = percentageUsed
        self.currentTBW = currentTBW
        self.estimatedRatedTBW = estimatedRatedTBW
        self.enduranceSource = enduranceSource
        self.averageDailyGigabytesWritten = averageDailyGigabytesWritten
        self.writeRateSource = writeRateSource
        self.activeHourlyGigabytesWritten = activeHourlyGigabytesWritten
        self.estimatedRemainingYears = estimatedRemainingYears
    }

    /// Remaining terabytes before reaching the rated/estimated endurance ceiling.
    public var remainingTBW: Double {
        max(0, estimatedRatedTBW - currentTBW)
    }

    /// Fraction of rated TBW already written, clamped to 0...1 for progress bars.
    public var tbwProgressFraction: Double {
        guard estimatedRatedTBW > 0 else { return 0 }
        return min(1.0, max(0.0, currentTBW / estimatedRatedTBW))
    }

    /// Human-readable remaining lifespan label (e.g. "~11.4 yrs remaining").
    public var formattedRemainingTime: String {
        Self.formatRemainingYears(estimatedRemainingYears, remainingHealthPercent: remainingHealthPercent)
    }

    /// Formats a remaining-years estimate cleanly for the UI.
    public static func formatRemainingYears(_ years: Double?, remainingHealthPercent: Int) -> String {
        if remainingHealthPercent <= 0 {
            return "End of rated life"
        }
        guard let years, years.isFinite else {
            return "Collecting usage data"
        }
        if years <= 0 {
            return "End of rated life"
        }
        if years >= 15 {
            return "15+ yrs remaining"
        }
        if years >= 1.0 {
            return String(format: "~%.1f yrs remaining", years)
        }
        let months = max(1, Int((years * 12.0).rounded()))
        return "~\(months) \(months == 1 ? "mo" : "mos") remaining"
    }
}
