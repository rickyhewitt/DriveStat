// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DriveStat",
    platforms: [
        .macOS(.v12)
    ],
    products: [
        .library(
            name: "DriveStatCore",
            targets: ["DriveStatCore"]
        ),
        .library(
            name: "DriveStatIOKit",
            targets: ["DriveStatIOKit"]
        ),
        .executable(
            name: "DriveStat",
            targets: ["DriveStatApp"]
        )
    ],
    targets: [
        // Pure Swift domain models, lifespan math, and service protocols.
        .target(
            name: "DriveStatCore",
            path: "Sources/DriveStatCore"
        ),

        // Minimal C bridge around macOS IOKit NVMe & ATA SMART COM interfaces.
        .target(
            name: "CIOKitSMART",
            path: "Sources/CIOKitSMART",
            publicHeadersPath: "include",
            linkerSettings: [
                .linkedFramework("IOKit", .when(platforms: [.macOS])),
                .linkedFramework("CoreFoundation", .when(platforms: [.macOS]))
            ]
        ),

        // macOS IOKit + DiskArbitration implementations of DriveStatCore protocols.
        .target(
            name: "DriveStatIOKit",
            dependencies: [
                "DriveStatCore",
                "CIOKitSMART"
            ],
            path: "Sources/DriveStatIOKit",
            linkerSettings: [
                .linkedFramework("IOKit", .when(platforms: [.macOS])),
                .linkedFramework("DiskArbitration", .when(platforms: [.macOS])),
                .linkedFramework("CoreFoundation", .when(platforms: [.macOS]))
            ]
        ),

        // Native SwiftUI macOS application.
        .executableTarget(
            name: "DriveStatApp",
            dependencies: [
                "DriveStatCore",
                "DriveStatIOKit"
            ],
            path: "Sources/DriveStatApp"
        ),

        // Unit tests for domain math, SMART decoding, and service orchestration.
        .testTarget(
            name: "DriveStatCoreTests",
            dependencies: ["DriveStatCore"],
            path: "Tests/DriveStatCoreTests"
        )
    ]
)
