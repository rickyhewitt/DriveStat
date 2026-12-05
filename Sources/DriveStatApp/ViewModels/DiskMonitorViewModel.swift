import Combine
import DriveStatCore
import Foundation

/// Observable state container driving the macOS DriveStat window.
@MainActor
final class DiskMonitorViewModel: ObservableObject {
    private let service: DiskHealthService
    private let estimator: LifespanEstimator

    @Published var disks: [DiskSnapshot] = []
    @Published var selectedDiskID: String? {
        didSet {
            if oldValue != selectedDiskID {
                simulatedDailyGB = nil
            }
        }
    }
    @Published var isLoading = false
    @Published var errorMessage: String?

    /// Optional user-adjusted daily write rate (GB/day) for the lifespan projection slider.
    @Published var simulatedDailyGB: Double?

    init(
        service: DiskHealthService,
        estimator: LifespanEstimator = LifespanEstimator()
    ) {
        self.service = service
        self.estimator = estimator
    }

    /// Physical internal drives sorted for the sidebar's Internal section.
    var internalDisks: [DiskSnapshot] {
        disks.filter { $0.descriptor.connectionKind == .internal }
    }

    /// Externally attached drives sorted for the sidebar's External section.
    var externalDisks: [DiskSnapshot] {
        disks.filter { $0.descriptor.connectionKind == .external }
    }

    /// Currently selected disk snapshot, falling back to the first discovered disk.
    var selectedDisk: DiskSnapshot? {
        guard let selectedDiskID else { return disks.first }
        return disks.first { $0.id == selectedDiskID } ?? disks.first
    }

    /// Re-scans physical disks and SMART telemetry, preserving the current selection if still present.
    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let snapshots = try await service.loadSnapshots()
            disks = snapshots
            if selectedDiskID == nil || !snapshots.contains(where: { $0.id == selectedDiskID }) {
                selectedDiskID = snapshots.first?.id
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Returns the active projected remaining years (either actual average or slider-simulated).
    func projectedRemainingYears(for lifespan: LifespanEstimate) -> Double? {
        if let simulatedDailyGB {
            return estimator.projectRemainingYears(
                remainingTBW: lifespan.remainingTBW,
                dailyGigabytesWritten: simulatedDailyGB
            )
        }
        return lifespan.estimatedRemainingYears
    }

    /// Clears any user-selected slider simulation and returns to the disk's baseline write rate.
    func resetSimulation() {
        simulatedDailyGB = nil
    }

    /// Pre-populated view model for SwiftUI `#Preview` blocks.
    static func preview() -> DiskMonitorViewModel {
        let vm = DiskMonitorViewModel(service: MockDiskProvider.makeService())
        vm.disks = MockDiskProvider.previewSnapshots
        vm.selectedDiskID = vm.disks.first?.id
        return vm
    }
}
