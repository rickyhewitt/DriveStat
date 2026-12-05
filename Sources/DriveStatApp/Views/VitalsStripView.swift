import DriveStatCore
import SwiftUI

/// Horizontal grid of key SMART vitals (Temperature, Power-On/Active Hours, Power Cycles, Media Errors).
struct VitalsStripView: View {
    let telemetry: SMARTTelemetry
    let hasActiveOnlyPowerOnHours: Bool

    private let columns = [
        GridItem(.adaptive(minimum: 130), spacing: 12)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            MetricTileView(
                title: "Temperature",
                value: telemetry.temperatureCelsius.map { "\($0) °C" } ?? "—",
                tint: (telemetry.temperatureCelsius ?? 0) >= 55 ? .orange : .primary,
                minimumScaleFactor: 0.85
            )

            MetricTileView(
                title: hasActiveOnlyPowerOnHours ? "Active Hours" : "Power-On Hours",
                value: formattedPowerOnHours,
                minimumScaleFactor: 0.85
            )
            .help(
                hasActiveOnlyPowerOnHours
                    ? "Apple Silicon NVMe pauses SMART Power-On Hours during sleep and idle low-power states, so this reflects active controller hours rather than calendar age."
                    : "Cumulative hours the drive has been powered on."
            )

            MetricTileView(
                title: "Power Cycles",
                value: telemetry.powerCycles?.formatted() ?? "—",
                minimumScaleFactor: 0.85
            )

            MetricTileView(
                title: "Media Errors",
                value: telemetry.mediaErrors?.formatted() ?? "—",
                tint: mediaErrorsTint,
                minimumScaleFactor: 0.85
            )
        }
    }

    private var formattedPowerOnHours: String {
        guard let hours = telemetry.powerOnHours else { return "—" }
        if hasActiveOnlyPowerOnHours {
            return "\(hours.formatted()) h"
        }
        let days = hours / 24
        return "\(hours.formatted()) h (\(days)d)"
    }

    private var mediaErrorsTint: Color {
        guard let errors = telemetry.mediaErrors else { return .primary }
        return errors == 0 ? .green : .red
    }
}
