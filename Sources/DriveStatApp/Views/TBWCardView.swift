import DriveStatCore
import SwiftUI

/// Hero card displaying cumulative Total Bytes Written (TBW), rated/estimated ceiling progress bar, and write rate.
struct TBWCardView: View {
    let lifespan: LifespanEstimate
    let status: DiskHealthStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("TOTAL BYTES WRITTEN (TBW)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(String(format: "%.1f TB", lifespan.currentTBW))
                        .font(.largeTitle.bold())
                        .monospacedDigit()

                    Spacer()

                    Text(enduranceLimitCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .help(enduranceHelpText)
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.quaternary)

                        Capsule()
                            .fill(status.accentColor)
                            .frame(width: max(8, proxy.size.width * lifespan.tbwProgressFraction))
                            .animation(.easeOut(duration: 0.45), value: lifespan.tbwProgressFraction)
                    }
                }
                .frame(height: 9)

                Text(writeRateCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .help(writeRateHelpText)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
    }

    private var enduranceLimitCaption: String {
        switch lifespan.enduranceSource {
        case .ratedDatabase:
            return String(format: "of %.0f TB rated", lifespan.estimatedRatedTBW)
        case .inferredFromWear, .capacityHeuristic:
            return String(format: "of %.0f TB est.", lifespan.estimatedRatedTBW)
        }
    }

    private var enduranceHelpText: String {
        switch lifespan.enduranceSource {
        case .ratedDatabase:
            return "Based on the manufacturer's published write limit for this drive model."
        case .inferredFromWear:
            return "Estimated from how much data has been written compared to this drive's reported wear."
        case .capacityHeuristic:
            return "Estimated from this drive's capacity, since the manufacturer doesn't publish an official write limit."
        }
    }

    private var writeRateCaption: String {
        switch lifespan.writeRateSource {
        case .observedHistory:
            if let avgDaily = lifespan.averageDailyGigabytesWritten {
                return String(format: "%.1f GB/day observed", avgDaily)
            }
        case .powerOnHours:
            if let avgDaily = lifespan.averageDailyGigabytesWritten {
                return String(format: "%.1f GB/day avg written", avgDaily)
            }
        case .typicalWorkload:
            if let hourly = lifespan.activeHourlyGigabytesWritten {
                return String(format: "%.1f GB/active hr", hourly)
            }
        }
        return "Collecting usage data…"
    }

    private var writeRateHelpText: String {
        switch lifespan.writeRateSource {
        case .observedHistory:
            return "Measured from actual TBW growth over calendar time."
        case .powerOnHours:
            return "Calculated from cumulative TBW divided by SMART Power-On Hours."
        case .typicalWorkload:
            return "Apple Silicon NVMe pauses SMART Power-On Hours during sleep and idle states. Calendar GB/day will be measured automatically after 24 hours."
        }
    }
}
