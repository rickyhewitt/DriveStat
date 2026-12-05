# Developing & Building DriveStat

## Requirements

- **macOS 12.0 (Monterey)** or later (Apple Silicon & Intel)
- **Xcode 15+** or **Swift 5.9+**

## Project Structure

Organized as a modular **Swift Package** (`Package.swift`) with zero external dependencies:

```
DriveStat/
├── Package.swift                  # Open directly in Xcode 15+
├── project.yml                    # Optional XcodeGen config for .app packaging
├── AppSupport/
│   ├── Assets.xcassets/           # macOS AppIcon set (16px–1024px)
│   ├── Info.plist
│   └── DriveStat.entitlements     # App Sandbox disabled for IOKit SMART access
├── Sources/
│   ├── DriveStatCore/             # Pure Swift models, lifespan math, & protocols
│   ├── CIOKitSMART/               # Small C bridge for IOKit NVMe & ATA SMART APIs
│   ├── DriveStatIOKit/            # macOS IOKit + DiskArbitration implementations
│   └── DriveStatApp/              # Native macOS 12+ SwiftUI interface
└── Tests/
    └── DriveStatCoreTests/        # Unit tests for TBW, lifespan, & service logic
```

## Building & Running from Source

### Option A: Open directly in Xcode (fastest)

```bash
open Package.swift
```

1. Select the **`DriveStat`** executable scheme and **My Mac** as the run destination.
2. Press **⌘R** to build and run against your live disks.
3. Press **⌘U** to run `DriveStatCoreTests`.

> **Tip — Demo Mode:** Pass `--demo` as a launch argument (or set `DRIVESTAT_DEMO=1` in the Xcode scheme) to preview the app with sample internal, Thunderbolt, aging, exceeded-TBW, and USB drives without exposing real hardware serial numbers.

### Option B: Build & run from the command line

```bash
swift build
swift test
swift run DriveStat              # Launch against live disks
swift run DriveStat --demo       # Launch with sample drives
swift run DriveStat --dump       # Print plain-text SMART diagnostics to stdout (combine with --demo for sample output)
```

### Option C: Build a standalone `.app` bundle (XcodeGen)

To generate an Xcode project for archiving, signing, or notarizing a `.app` bundle:

```bash
brew install xcodegen
xcodegen generate
open DriveStat.xcodeproj
```

> **Why App Sandbox is disabled:** Reading macOS IOKit NVMe/ATA SMART user clients requires running outside the Mac App Store sandbox (standard for direct DMG / zip distribution).

## Testing

Unit tests live in `Tests/DriveStatCoreTests/` and use `MockDiskProvider` and stub readers, so they run deterministically without requiring physical SMART hardware.

### Test Suites

- **`DiskHealthServiceTests`** — disk sorting (internal before external), SMART reader fallback ordering, unavailable-SMART USB handling, and model-name capacity normalization.
- **`DiskReportFormatterTests`** — plain-text report formatting for `--dump` CLI output and timestamped exported reports, empty-drive handling, and default export filenames.
- **`LifespanEstimatorTests`** — NVMe data-unit TBW conversion, rated/inferred/heuristic endurance resolution, health status classification, Apple Silicon active-only Power-On Hours handling, `FileWriteHistoryStore` calendar write-rate tracking, exceeded-TBW edge cases, and projection slider stops.

### Running Tests

```bash
swift test                                                     # Run full test suite
swift test --filter LifespanEstimatorTests                     # Run a single suite
swift test --sanitize=address --sanitize=undefined             # Run with ASan & UBSan
```

In Xcode, press **⌘U** with the **`DriveStat`** scheme selected. All tests also run automatically on push and pull requests via GitHub Actions (`.github/workflows/ci.yml`) on `macos-15` and `macos-latest`.

## Architecture & Extensibility

Core logic (`DriveStatCore`) does not import IOKit or SwiftUI. All hardware access sits behind two small protocols:

- `DiskDiscovering` — discovers physical drives
- `SMARTTelemetryReading` — reads SMART telemetry for a given drive

`DiskHealthService` accepts an array of `[any SMARTTelemetryReading]` readers and tries them in order. Additional backends (such as SAT USB bridge support or custom drive health checks) can be added as new conformers without touching the core math or UI.
