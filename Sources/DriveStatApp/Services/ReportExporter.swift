import AppKit
import DriveStatCore
import Foundation
import UniformTypeIdentifiers

/// Presents a native macOS save dialog and writes a plain-text drive health report (`.txt`).
@MainActor
enum ReportExporter {
    private static var isPresentingPanel = false

    static func export(snapshots: [DiskSnapshot], generatedAt: Date = Date()) {
        guard !isPresentingPanel else { return }

        let reportText = DiskReportFormatter.format(snapshots, generatedAt: generatedAt)

        let panel = NSSavePanel()
        panel.title = "Export Drive Report"
        panel.prompt = "Export"
        panel.nameFieldStringValue = DiskReportFormatter.defaultFilename(for: generatedAt)
        panel.allowedContentTypes = [.plainText]
        panel.allowsOtherFileTypes = false
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false

        isPresentingPanel = true

        let handleResponse: (NSApplication.ModalResponse) -> Void = { response in
            isPresentingPanel = false
            guard response == .OK, let url = panel.url else { return }
            do {
                try reportText.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                presentWriteError(error, destination: url)
            }
        }

        if let window = NSApp.keyWindow ?? NSApp.mainWindow, window.attachedSheet == nil {
            panel.beginSheetModal(for: window, completionHandler: handleResponse)
        } else {
            handleResponse(panel.runModal())
        }
    }

    private static func presentWriteError(_ error: Error, destination: URL) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Could Not Export Report"
        alert.informativeText = "DriveStat could not save the report to “\(destination.lastPathComponent)”:\n\(error.localizedDescription)"
        alert.addButton(withTitle: "OK")

        if let window = NSApp.keyWindow ?? NSApp.mainWindow, window.attachedSheet == nil {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }
}
