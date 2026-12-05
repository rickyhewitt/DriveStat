import AppKit
import DriveStatCore
import DriveStatIOKit
import Foundation
import SwiftUI

/// Thread-safe box used to pass the CLI exit status back from the detached async task.
private final class LockedExitCode: @unchecked Sendable {
    private let lock = NSLock()
    private var code: Int32 = 0

    func set(_ value: Int32) {
        lock.lock()
        code = value
        lock.unlock()
    }

    func get() -> Int32 {
        lock.lock()
        defer { lock.unlock() }
        return code
    }
}

/// Process entry point supporting both headless CLI diagnostics (`--dump`) and the macOS SwiftUI app.
@main
enum DriveStatEntry {
    static func main() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--dump") {
            let useMockData = args.contains("--demo")
                || ProcessInfo.processInfo.environment["DRIVESTAT_DEMO"] == "1"
            let service: DiskHealthService = useMockData
                ? MockDiskProvider.makeService()
                : IOKitDiskHealthServiceFactory.makeLiveService()

            let semaphore = DispatchSemaphore(value: 0)
            let exitCode = LockedExitCode()

            Task.detached {
                do {
                    let snapshots = try await service.loadSnapshots()
                    print(DiskReportFormatter.format(snapshots), terminator: "")
                } catch {
                    fputs("DriveStat error: \(error.localizedDescription)\n", stderr)
                    exitCode.set(1)
                }
                semaphore.signal()
            }

            semaphore.wait()
            exit(exitCode.get())
        }

        DriveStatApp.main()
    }
}

/// AppKit delegate that activates the app when launched as an unbundled `swift run` executable.
final class DriveStatAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure `swift run DriveStat` (unbundled executable) activates as a normal foreground GUI app.
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Main macOS SwiftUI application defining the primary window and File menu commands
/// (`Refresh Disks` and `Export Report…`).
struct DriveStatApp: App {
    @NSApplicationDelegateAdaptor(DriveStatAppDelegate.self) private var appDelegate
    @StateObject private var viewModel: DiskMonitorViewModel

    init() {
        let useMockData = ProcessInfo.processInfo.arguments.contains("--demo")
            || ProcessInfo.processInfo.environment["DRIVESTAT_DEMO"] == "1"

        let service: DiskHealthService = useMockData
            ? MockDiskProvider.makeService()
            : IOKitDiskHealthServiceFactory.makeLiveService()

        _viewModel = StateObject(wrappedValue: DiskMonitorViewModel(service: service))
    }

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: viewModel)
                .frame(minWidth: 760, idealWidth: 920, minHeight: 500, idealHeight: 600)
        }
        .applyDefaultWindowSize()
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Refresh Disks") {
                    Task { await viewModel.refresh() }
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(viewModel.isLoading)
            }

            CommandGroup(replacing: .importExport) {
                Button("Export Report…") {
                    ReportExporter.export(snapshots: viewModel.disks)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(viewModel.isLoading)
            }
        }
    }
}

private extension Scene {
    func applyDefaultWindowSize() -> some Scene {
        if #available(macOS 13.0, *) {
            return defaultSize(width: 920, height: 600)
        } else {
            return self
        }
    }
}
