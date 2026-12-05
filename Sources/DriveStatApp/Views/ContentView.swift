import DriveStatCore
import SwiftUI

/// Root split-view window hosting the physical disk sidebar and selected drive detail pane.
struct ContentView: View {
    @ObservedObject var viewModel: DiskMonitorViewModel

    var body: some View {
        splitContainer
            .navigationTitle("DriveStat")
            .task {
                if viewModel.disks.isEmpty {
                    await viewModel.refresh()
                }
            }
    }

    /// Uses `NavigationSplitView` on macOS 13+ with a `NavigationView` fallback for macOS 12.
    @ViewBuilder
    private var splitContainer: some View {
        if #available(macOS 13.0, *) {
            NavigationSplitView {
                sidebar
                    .navigationSplitViewColumnWidth(min: 240, ideal: 270, max: 320)
            } detail: {
                detail
                    .background(Color(nsColor: .windowBackgroundColor))
                    .hideWindowToolbarBackground()
            }
        } else {
            NavigationView {
                sidebar
                    .frame(minWidth: 240, idealWidth: 270, maxWidth: 320)
                detail
            }
        }
    }

    private var sidebar: some View {
        List(selection: $viewModel.selectedDiskID) {
            if !viewModel.internalDisks.isEmpty {
                Section("Internal") {
                    ForEach(viewModel.internalDisks) { snapshot in
                        DiskSidebarRow(snapshot: snapshot)
                            .tag(snapshot.id)
                    }
                }
            }

            if !viewModel.externalDisks.isEmpty {
                Section("External") {
                    ForEach(viewModel.externalDisks) { snapshot in
                        DiskSidebarRow(snapshot: snapshot)
                            .tag(snapshot.id)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                Divider()
                HStack {
                    Text("\(viewModel.disks.count) physical \(viewModel.disks.count == 1 ? "disk" : "disks")")
                    Spacer()
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            .background(.bar)
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let selected = viewModel.selectedDisk {
            DiskDetailView(
                snapshot: selected,
                simulatedDailyGB: $viewModel.simulatedDailyGB,
                projectedYears: selected.lifespan.flatMap { viewModel.projectedRemainingYears(for: $0) },
                onResetSimulation: viewModel.resetSimulation
            )
        } else if viewModel.isLoading {
            ProgressView("Scanning disks…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage = viewModel.errorMessage {
            emptyStateView(
                title: "Unable to Read Disks",
                systemImage: "exclamationmark.triangle",
                description: errorMessage
            )
        } else {
            emptyStateView(
                title: "No Physical Disks Found",
                systemImage: "internaldrive",
                description: "Connect a drive or choose File → Refresh Disks (⌘R) to scan again."
            )
        }
    }

    private func emptyStateView(
        title: String,
        systemImage: String,
        description: String
    ) -> some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
            Text(description)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

#Preview {
    ContentView(viewModel: .preview())
        .frame(width: 920, height: 600)
}

private extension View {
    /// Removes the translucent toolbar bar chrome above the detail column on macOS 13+.
    @ViewBuilder
    func hideWindowToolbarBackground() -> some View {
        if #available(macOS 15.0, *) {
            self.toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        } else if #available(macOS 13.0, *) {
            self.toolbarBackground(.hidden, for: .windowToolbar)
        } else {
            self
        }
    }
}
