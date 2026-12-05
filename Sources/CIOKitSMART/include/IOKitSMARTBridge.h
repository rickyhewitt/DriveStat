#ifndef DS_IOKIT_SMART_BRIDGE_H
#define DS_IOKIT_SMART_BRIDGE_H

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Normalized NVMe SMART/Health log values returned from macOS IOKit.
typedef struct DSNVMeSMARTResult {
    bool valid;
    uint8_t criticalWarning;
    bool hasTemperature;
    int32_t temperatureCelsius;
    uint8_t availableSpare;
    uint8_t percentageUsed;
    uint64_t dataUnitsReadLow;
    uint64_t dataUnitsReadHigh;
    uint64_t dataUnitsWrittenLow;
    uint64_t dataUnitsWrittenHigh;
    uint64_t powerCyclesLow;
    uint64_t powerOnHoursLow;
    uint64_t unsafeShutdownsLow;
    uint64_t mediaErrorsLow;
} DSNVMeSMARTResult;

/// Normalized ATA/SATA SMART values returned from macOS IOKit.
typedef struct DSATASMARTResult {
    bool valid;
    bool hasTemperature;
    int32_t temperatureCelsius;
    bool hasPowerOnHours;
    uint64_t powerOnHours;
    bool hasPowerCycles;
    uint64_t powerCycles;
    bool hasTotalLBAsWritten;
    uint64_t totalLBAsWritten;
    bool hasPercentageUsed;
    int32_t percentageUsed;
    bool hasMediaErrors;
    uint64_t mediaErrors;
} DSATASMARTResult;

/// Reads NVMe SMART telemetry for a whole-disk BSD name (e.g. "disk0").
/// Returns true if the disk exposes `NVMe SMART Capable` and the read succeeded.
bool ds_read_nvme_smart_for_bsd_name(const char *bsdName, DSNVMeSMARTResult *outResult);

/// Reads ATA/SATA SMART telemetry for a whole-disk BSD name (e.g. "disk0").
/// Returns true if the disk exposes `SMART Capable` and the read succeeded.
bool ds_read_ata_smart_for_bsd_name(const char *bsdName, DSATASMARTResult *outResult);

#ifdef __cplusplus
}
#endif

#endif /* DS_IOKIT_SMART_BRIDGE_H */
