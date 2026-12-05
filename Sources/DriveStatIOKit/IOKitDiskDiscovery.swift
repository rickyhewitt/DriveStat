import DriveStatCore
import Foundation

#if os(macOS)
import DiskArbitration
import IOKit
import IOKit.storage

/// Discovers physical internal and external disks on macOS using IOKit + DiskArbitration.
public struct IOKitDiskDiscovery: DiskDiscovering, Sendable {
    public init() {}

    public func discoverDisks() async throws -> [DiskDescriptor] {
        await Task.detached(priority: .userInitiated) {
            Self.enumeratePhysicalDisks()
        }.value
    }

    /// Enumerates physical `IOBlockStorageDevice` entries, filtering out virtual/RAM/image disks.
    private static func enumeratePhysicalDisks() -> [DiskDescriptor] {
        guard let matching = IOServiceMatching("IOBlockStorageDevice") else {
            return []
        }

        var iterator: io_iterator_t = 0
        let result = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard result == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        let session = DASessionCreate(kCFAllocatorDefault)
        let mountedVolumeMap = buildMountedVolumeMap(session: session)
        let rootVolumeName = (try? URL(fileURLWithPath: "/")
            .resourceValues(forKeys: [.volumeNameKey]).volumeName) ?? "Macintosh HD"

        var seenBSDNames = Set<String>()
        var disks: [DiskDescriptor] = []

        while case let device = IOIteratorNext(iterator), device != 0 {
            defer { IOObjectRelease(device) }

            let deviceProps = copyProperties(of: device)
            let deviceChars = deviceProps["Device Characteristics"] as? [String: Any] ?? [:]
            let protocolChars = deviceProps["Protocol Characteristics"] as? [String: Any] ?? [:]

            let physicalInterconnect = (protocolChars["Physical Interconnect"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if isVirtualInterconnect(physicalInterconnect) {
                continue
            }

            guard let wholeMedia = findWholeIOMedia(under: device) else {
                continue
            }
            defer { IOObjectRelease(wholeMedia) }

            let mediaProps = copyProperties(of: wholeMedia)
            guard let bsdName = mediaProps[kIOBSDNameKey] as? String,
                  !bsdName.isEmpty,
                  seenBSDNames.insert(bsdName).inserted else {
                continue
            }

            let capacityBytes = (mediaProps[kIOMediaSizeKey] as? NSNumber)?.uint64Value ?? 0
            guard capacityBytes > 0 else {
                continue
            }

            // Enrich with DiskArbitration metadata when available.
            let daDesc = session.flatMap { copyDiskDescription(bsdName: bsdName, session: $0) }

            let rawModel = (deviceChars["Product Name"] as? String)
                ?? (daDesc?[kDADiskDescriptionDeviceModelKey as String] as? String)
                ?? (mediaProps["IOMediaName"] as? String)
                ?? bsdName
            let modelName = rawModel.trimmingCharacters(in: .whitespacesAndNewlines)

            let serial = (deviceChars["Serial Number"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let firmware = (deviceChars["Product Revision Level"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

            let mediumType = (deviceChars["Medium Type"] as? String)?.lowercased() ?? ""
            let isSolidState = mediumType.isEmpty || mediumType.contains("solid")

            let location = (protocolChars["Physical Interconnect Location"] as? String)?.lowercased() ?? ""
            let daIsInternal = daDesc?[kDADiskDescriptionDeviceInternalKey as String] as? Bool
            let isInternal: Bool
            if location.contains("internal") {
                isInternal = true
            } else if location.contains("external") {
                isInternal = false
            } else {
                isInternal = daIsInternal ?? false
            }

            let busProtocol = formatBusProtocol(
                interconnect: physicalInterconnect,
                isInternal: isInternal,
                modelName: modelName
            )

            let mountedInfo = mountedVolumeMap[bsdName]
            let displayName = mountedInfo?.volumeName
                ?? (daDesc?[kDADiskDescriptionVolumeNameKey as String] as? String)
                ?? (isInternal && bsdName == "disk0" ? rootVolumeName : modelName)

            let mountPoint = mountedInfo?.mountPath
                ?? (daDesc?[kDADiskDescriptionVolumePathKey as String] as? URL)?.path
                ?? (isInternal && bsdName == "disk0" ? "/" : nil)

            disks.append(
                DiskDescriptor(
                    id: bsdName,
                    bsdPath: "/dev/\(bsdName)",
                    displayName: displayName,
                    modelName: modelName,
                    serialNumber: serial?.isEmpty == false ? serial : nil,
                    firmwareRevision: firmware?.isEmpty == false ? firmware : nil,
                    capacityBytes: capacityBytes,
                    busProtocol: busProtocol,
                    connectionKind: isInternal ? .internal : .external,
                    mountPoint: mountPoint,
                    isSolidState: isSolidState
                )
            )
        }

        return disks
    }

    private static func isVirtualInterconnect(_ interconnect: String) -> Bool {
        let lower = interconnect.lowercased()
        return lower.contains("virtual") || lower.contains("disk image") || lower.contains("ram")
    }

    /// Normalizes raw IOKit interconnect strings into concise display labels.
    private static func formatBusProtocol(
        interconnect: String,
        isInternal: Bool,
        modelName: String
    ) -> String {
        let upper = interconnect.uppercased()
        if upper.contains("APPLE FABRIC") {
            return "Apple Fabric NVMe"
        }
        if upper.contains("PCI-EXPRESS") || upper.contains("PCIE") || upper.contains("NVME") {
            return isInternal ? "PCIe NVMe" : "Thunderbolt / PCIe NVMe"
        }
        if upper.contains("USB") {
            return "USB Mass Storage"
        }
        if upper.contains("SATA") || upper.contains("ATA") {
            return "SATA"
        }
        if !interconnect.isEmpty {
            return interconnect
        }
        return modelName.uppercased().contains("APPLE SSD") ? "Apple Fabric NVMe" : "Storage Bus"
    }

    /// Walks children of an `IOBlockStorageDevice` to locate its whole-disk `IOMedia` entry (`Whole == true`).
    private static func findWholeIOMedia(under device: io_registry_entry_t) -> io_registry_entry_t? {
        var childIterator: io_iterator_t = 0
        let kr = IORegistryEntryCreateIterator(
            device,
            kIOServicePlane,
            IOOptionBits(kIORegistryIterateRecursively),
            &childIterator
        )
        guard kr == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(childIterator) }

        while case let entry = IOIteratorNext(childIterator), entry != 0 {
            if IOObjectConformsTo(entry, kIOMediaClass) != 0 {
                let props = copyProperties(of: entry)
                let isWhole = (props[kIOMediaWholeKey] as? Bool) ?? false
                if isWhole {
                    return entry
                }
            }
            IOObjectRelease(entry)
        }
        return nil
    }

    private static func copyProperties(of entry: io_registry_entry_t) -> [String: Any] {
        var unmanagedProps: Unmanaged<CFMutableDictionary>?
        let kr = IORegistryEntryCreateCFProperties(entry, &unmanagedProps, kCFAllocatorDefault, 0)
        guard kr == KERN_SUCCESS, let dict = unmanagedProps?.takeRetainedValue() as? [String: Any] else {
            return [:]
        }
        return dict
    }

    private static func copyDiskDescription(bsdName: String, session: DASession) -> [String: Any]? {
        guard let disk = DADiskCreateFromBSDName(kCFAllocatorDefault, session, bsdName),
              let desc = DADiskCopyDescription(disk) as? [String: Any] else {
            return nil
        }
        return desc
    }

    /// Maps whole-disk BSD names (e.g. "disk0", "disk4") to a friendly mounted volume name & path.
    private static func buildMountedVolumeMap(
        session: DASession?
    ) -> [String: (volumeName: String, mountPath: String)] {
        guard let session else { return [:] }
        guard let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: [.volumeNameKey],
            options: [.skipHiddenVolumes]
        ) else {
            return [:]
        }

        var map: [String: (String, String)] = [:]
        for url in urls {
            guard let daDisk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, url as CFURL),
                  let desc = DADiskCopyDescription(daDisk) as? [String: Any],
                  let partitionBSD = desc[kDADiskDescriptionMediaBSDNameKey as String] as? String else {
                continue
            }

            let volumeName = (desc[kDADiskDescriptionVolumeNameKey as String] as? String)
                ?? (try? url.resourceValues(forKeys: [.volumeNameKey]).volumeName)
                ?? url.lastPathComponent

            let wholeBSD = wholeDiskBSDName(from: partitionBSD)
            // Prefer "/" (root volume) if multiple volumes share a physical disk.
            if map[wholeBSD] == nil || url.path == "/" {
                map[wholeBSD] = (volumeName, url.path)
            }
        }
        return map
    }

    /// Extracts "disk4" from partition names like "disk4s1" or "disk3s1s1".
    private static func wholeDiskBSDName(from bsdName: String) -> String {
        guard bsdName.hasPrefix("disk") else { return bsdName }
        let suffix = bsdName.dropFirst(4)
        let digits = suffix.prefix { $0.isNumber }
        return digits.isEmpty ? bsdName : "disk\(digits)"
    }
}
#endif
