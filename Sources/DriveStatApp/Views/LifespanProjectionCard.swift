import DriveStatCore
import SwiftUI

/// Interactive slider allowing users to project remaining drive lifespan across rounded daily write rates
/// scaled around the disk's actual average write rate.
struct LifespanProjectionCard: View {
    let lifespan: LifespanEstimate
    @Binding var simulatedDailyGB: Double?
    let onReset: () -> Void

    private var stops: [Double] {
        LifespanEstimator.projectionStops(forBaselineDailyGB: lifespan.averageDailyGigabytesWritten)
    }

    private var baselineDailyGB: Double {
        lifespan.averageDailyGigabytesWritten ?? LifespanEstimator.typicalMacDailyGigabytes
    }

    private var baselineStopIndex: Int {
        LifespanEstimator.nearestProjectionStopIndex(for: baselineDailyGB, in: stops)
    }

    private var activeDailyGB: Double {
        simulatedDailyGB ?? baselineDailyGB
    }

    private var selectedStopIndex: Int {
        LifespanEstimator.nearestProjectionStopIndex(for: activeDailyGB, in: stops)
    }

    private var displayedStopGB: Double {
        stops[selectedStopIndex]
    }

    /// Maps discrete slider notch indices to `simulatedDailyGB`, clearing simulation when returned to the default notch.
    private var sliderBinding: Binding<Double> {
        Binding(
            get: { Double(selectedStopIndex) },
            set: { newValue in
                let index = min(stops.count - 1, max(0, Int(newValue.rounded())))
                simulatedDailyGB = (index == baselineStopIndex) ? nil : stops[index]
            }
        )
    }

    private var resetLabel: String {
        let defaultStop = Int(stops[baselineStopIndex].rounded())
        return lifespan.writeRateSource == .typicalWorkload
            ? "Reset (\(defaultStop) GB/day)"
            : "Use actual avg"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Lifespan Projection")
                    .font(.subheadline.weight(.semibold))

                Spacer()

                if simulatedDailyGB != nil {
                    Button(resetLabel, action: onReset)
                        .buttonStyle(.link)
                        .font(.caption)
                }
            }

            HStack(spacing: 14) {
                Slider(value: sliderBinding, in: 0...Double(stops.count - 1), step: 1)

                Text("\(Int(displayedStopGB.rounded())) GB / day")
                    .font(.caption.monospaced())
                    .monospacedDigit()
                    .frame(minWidth: 90, alignment: .trailing)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }
}
