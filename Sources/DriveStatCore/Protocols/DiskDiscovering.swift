import Foundation

/// Discovers physical storage devices attached to the system.
///
/// Keeping discovery behind a simple protocol makes it easy to test with mock
/// drives and leaves a clean seam if additional discovery backends are added later.
public protocol DiskDiscovering: Sendable {
    func discoverDisks() async throws -> [DiskDescriptor]
}
