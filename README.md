# DriveStat

[![CI](https://github.com/rickyhewitt/DriveStat/actions/workflows/ci.yml/badge.svg)](https://github.com/rickyhewitt/DriveStat/actions/workflows/ci.yml)

A simple, clean, native macOS disk health app.

## Screenshots

![DriveStat - Internal drive](images/screenshot1.png)

![DriveStat - Degraded external drive](images/screenshot2.png)

## Requirements

- **macOS 12.0 (Monterey)** or later (Apple Silicon & Intel)

## Features

- **Estimated Lifespan** — remaining health gauge, rated TBW progress, daily write rate, and an interactive projection slider to estimate remaining lifespan.
- **SMART Vitals** — temperature, power-on / active hours, power cycles, and media errors.
- **Report Export & CLI Diagnostics** — export health information to a file (**File -> Export Report...**, `⌘⇧E`) or print diagnostics to the terminal with `--dump`.

## Installation & Usage

1. Download the latest release from the [Releases](https://github.com/rickyhewitt/DriveStat/releases) page.
2. Open the downloaded archive and move **DriveStat.app** to your **Applications** folder.
3. Launch **DriveStat** to view your internal and external physical drives.

### First Launch

DriveStat is currently not notarized with an Apple Developer certificate, so **macOS will block it on first launch.** To open it:

- **Via System Settings:** Try opening **DriveStat** once, then open **System Settings -> Privacy & Security**, scroll down to **Security**, and click **Open Anyway**. *(On macOS 12–14, you can also Control-click `DriveStat.app` and choose **Open**.)*
- **Via Terminal:** Remove the download quarantine attribute from the app bundle:

```bash
xattr -dr com.apple.quarantine /Applications/DriveStat.app
```

### Shortcuts & CLI

- **Refresh Disks:** **File -> Refresh Disks** (`⌘R`)
- **Export Report:** **File -> Export Report...** (`⌘⇧E`) saves a plain-text `.txt` health report.
- **Terminal Diagnostics:** Print a plain-text SMART report directly to stdout:

```bash
/Applications/DriveStat.app/Contents/MacOS/DriveStat --dump
```

## USB SMART Pass-Through Limitations

macOS natively exposes SMART telemetry for:

- **Internal NVMe SSDs** (Apple Silicon & Intel)
- **External Thunderbolt / USB4 PCIe NVMe enclosures**
- **Internal & supported SATA drives**

Standard **USB Mass Storage / UASP enclosures** generally do **not** support native macOS IOKit SMART pass-through because macOS's built-in USB storage driver does not forward SAT (SCSI-to-ATA Translation) or NVMe-over-USB SMART commands without third-party kernel extensions (which are deprecated on modern macOS). DriveStat detects these drives and clearly labels SMART telemetry as unavailable rather than showing misleading values.

## Building from Source

Interested in building DriveStat yourself or exploring the codebase? See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Contributing

Contributions are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.

## License

DriveStat is licensed under the **MIT License** — see [LICENSE.md](LICENSE.md) for details.
