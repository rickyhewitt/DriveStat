import DriveStatCore
import SwiftUI

extension DiskHealthStatus {
    /// Semantic macOS accent color representing this health status.
    var accentColor: Color {
        switch severity {
        case .healthy:
            return .green
        case .warning:
            return .orange
        case .critical:
            return .red
        case .unknown:
            return .secondary
        }
    }
}

extension DiskDescriptor {
    /// Native SF Symbol name representing this disk's connection type.
    var symbolName: String {
        switch connectionKind {
        case .internal:
            return "internaldrive"
        case .external:
            return "externaldrive"
        }
    }
}

extension View {
    /// Applies the standard DriveStat rounded card background and hairline border.
    func cardSurface(cornerRadius: CGFloat = 12) -> some View {
        self
            .background(
                Color(nsColor: .controlBackgroundColor),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(.separator, lineWidth: 1)
            )
    }
}

/// Compact two-line metric tile shared by `VitalsStripView` and `SMARTUnavailableView`.
struct MetricTileView: View {
    let title: String
    let value: String
    var tint: Color = .primary
    var truncationMode: Text.TruncationMode = .tail
    var minimumScaleFactor: CGFloat = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.weight(.semibold))
                .foregroundStyle(tint)
                .monospacedDigit()
                .lineLimit(1)
                .truncationMode(truncationMode)
                .minimumScaleFactor(minimumScaleFactor)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 10)
    }
}
