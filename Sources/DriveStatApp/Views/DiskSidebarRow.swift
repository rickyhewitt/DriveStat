import DriveStatCore
import SwiftUI

/// Compact sidebar list row showing drive icon, display name, model, and health percentage.
struct DiskSidebarRow: View {
    let snapshot: DiskSnapshot

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: snapshot.descriptor.symbolName)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28, height: 28)
                .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(snapshot.descriptor.displayName)
                        .font(.body.weight(.medium))
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    HStack(spacing: 4) {
                        Circle()
                            .fill(snapshot.status.accentColor)
                            .frame(width: 7, height: 7)
                        Text(snapshot.status.sidebarLabel)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(snapshot.status.accentColor)
                            .monospacedDigit()
                    }
                }

                Text(snapshot.descriptor.formattedModelName)
                    .lineLimit(1)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
    }
}

#Preview {
    List {
        ForEach(MockDiskProvider.previewSnapshots) { snapshot in
            DiskSidebarRow(snapshot: snapshot)
        }
    }
    .listStyle(.sidebar)
    .frame(width: 280, height: 300)
}
