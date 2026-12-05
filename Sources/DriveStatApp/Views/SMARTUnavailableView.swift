import DriveStatCore
import SwiftUI

/// Fallback detail view shown when a drive's bus (e.g. standard USB Mass Storage) does not expose SMART telemetry.
struct SMARTUnavailableView: View {
    let descriptor: DiskDescriptor

    private let infoColumns = [
        GridItem(.adaptive(minimum: 160), spacing: 12)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "info.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.orange)

                VStack(alignment: .leading, spacing: 6) {
                    Text("SMART Telemetry Not Exposed Over This Bus")
                        .font(.headline)

                    Text("macOS does not pass SMART health commands through most standard USB Mass Storage enclosures. Basic drive identity is still shown via IOKit & DiskArbitration, while TBW and lifespan require PCIe/Thunderbolt/USB4 NVMe or a SAT SMART driver.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()

            LazyVGrid(columns: infoColumns, spacing: 12) {
                MetricTileView(title: "Capacity", value: descriptor.formattedCapacity, truncationMode: .middle)
                MetricTileView(title: "Bus Protocol", value: descriptor.busProtocol, truncationMode: .middle)
                MetricTileView(title: "Mount Point", value: descriptor.mountPoint ?? "Not Mounted", truncationMode: .middle)
            }
        }
    }
}
