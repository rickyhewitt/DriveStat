import DriveStatCore
import SwiftUI

/// Hero card displaying the remaining endurance ring, projected years remaining, and write-rate basis.
struct LifespanCardView: View {
    let lifespan: LifespanEstimate
    let status: DiskHealthStatus
    let simulatedDailyGB: Double?
    let projectedYears: Double?

    private var ringProgress: Double {
        Double(lifespan.remainingHealthPercent) / 100.0
    }

    private var remainingHeadline: String {
        LifespanEstimate.formatRemainingYears(
            projectedYears,
            remainingHealthPercent: lifespan.remainingHealthPercent
        )
    }

    private var explanationText: String {
        let tbLeft = String(format: "%.0f\u{00A0}TB left", lifespan.remainingTBW)
        if let simulatedDailyGB {
            return String(format: "Simulated at %.0f\u{00A0}GB/day (%@)", simulatedDailyGB, tbLeft)
        }
        guard let avgDaily = lifespan.averageDailyGigabytesWritten else {
            return "Based on \(lifespan.percentageUsed)% firmware wear"
        }
        switch lifespan.writeRateSource {
        case .observedHistory:
            return String(format: "At %.1f\u{00A0}GB/day observed (%@)", avgDaily, tbLeft)
        case .powerOnHours:
            return String(format: "At %.1f\u{00A0}GB/day avg (%@)", avgDaily, tbLeft)
        case .typicalWorkload:
            return String(format: "Est. at %.0f\u{00A0}GB/day (%@)", avgDaily, tbLeft)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("ESTIMATED LIFESPAN")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 16) {
                ZStack {
                    // Inset by half the stroke width (4 pt) so the 8 pt ring sits flush inside its 80×80 frame.
                    Circle()
                        .inset(by: 4)
                        .stroke(.quaternary, lineWidth: 8)

                    Circle()
                        .inset(by: 4)
                        .trim(from: 0, to: ringProgress)
                        .stroke(
                            status.accentColor,
                            style: StrokeStyle(lineWidth: 8, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.45), value: ringProgress)

                    VStack(spacing: 1) {
                        Text("\(lifespan.remainingHealthPercent)%")
                            .font(.headline.bold())
                            .monospacedDigit()
                        Text("left")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 80, height: 80)

                VStack(alignment: .leading, spacing: 4) {
                    Text(remainingHeadline)
                        .font(.title3.bold())
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)

                    Text(explanationText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
    }
}
