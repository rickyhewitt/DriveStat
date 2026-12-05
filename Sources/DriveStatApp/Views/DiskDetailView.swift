import DriveStatCore
import SwiftUI

/// Main detail canvas displaying drive identity, lifespan & TBW hero cards, vitals, and projection controls.
struct DiskDetailView: View {
    let snapshot: DiskSnapshot
    @Binding var simulatedDailyGB: Double?
    let projectedYears: Double?
    let onResetSimulation: () -> Void

    private let heroColumns = [
        GridItem(.adaptive(minimum: 260), spacing: 16, alignment: .top)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                Divider()

                if let telemetry = snapshot.telemetry, let lifespan = snapshot.lifespan {
                    LazyVGrid(columns: heroColumns, spacing: 16) {
                        LifespanCardView(
                            lifespan: lifespan,
                            status: snapshot.status,
                            simulatedDailyGB: simulatedDailyGB,
                            projectedYears: projectedYears
                        )

                        TBWCardView(
                            lifespan: lifespan,
                            status: snapshot.status
                        )
                    }

                    VitalsStripView(
                        telemetry: telemetry,
                        hasActiveOnlyPowerOnHours: snapshot.descriptor.hasActiveOnlyPowerOnHours
                    )

                    LifespanProjectionCard(
                        lifespan: lifespan,
                        simulatedDailyGB: $simulatedDailyGB,
                        onReset: onResetSimulation
                    )
                } else {
                    SMARTUnavailableView(descriptor: snapshot.descriptor)
                }
            }
            .padding(24)
        }
        .clipped()
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: snapshot.descriptor.symbolName)
                .font(.title)
                .foregroundStyle(.tint)
                .frame(width: 48, height: 48)
                .cardSurface()

            VStack(alignment: .leading, spacing: 4) {
                Text(snapshot.descriptor.formattedModelName)
                    .font(.title2.weight(.semibold))
                    .lineLimit(1)

                Text(subtitleText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Spacer(minLength: 12)

            HStack(spacing: 6) {
                Circle()
                    .fill(snapshot.status.accentColor)
                    .frame(width: 8, height: 8)
                Text(snapshot.status.badgeLabel)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
            }
            .foregroundStyle(snapshot.status.accentColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(snapshot.status.accentColor.opacity(0.1), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(snapshot.status.accentColor.opacity(0.5), lineWidth: 1)
            )
        }
    }

    private var subtitleText: String {
        [
            snapshot.descriptor.displayName,
            snapshot.descriptor.bsdPath,
            snapshot.descriptor.formattedCapacity,
            snapshot.descriptor.busProtocol
        ].joined(separator: "  •  ")
    }
}

#Preview("Healthy Internal NVMe") {
    DiskDetailView(
        snapshot: MockDiskProvider.previewSnapshots[0],
        simulatedDailyGB: .constant(nil),
        projectedYears: MockDiskProvider.previewSnapshots[0].lifespan?.estimatedRemainingYears,
        onResetSimulation: {}
    )
    .frame(width: 660, height: 560)
}

#Preview("SMART Unavailable USB") {
    DiskDetailView(
        snapshot: MockDiskProvider.previewSnapshots[3],
        simulatedDailyGB: .constant(nil),
        projectedYears: nil,
        onResetSimulation: {}
    )
    .frame(width: 660, height: 420)
}

#Preview("Exceeded TBW External") {
    DiskDetailView(
        snapshot: MockDiskProvider.previewSnapshots[4],
        simulatedDailyGB: .constant(nil),
        projectedYears: MockDiskProvider.previewSnapshots[4].lifespan?.estimatedRemainingYears,
        onResetSimulation: {}
    )
    .frame(width: 660, height: 560)
}
