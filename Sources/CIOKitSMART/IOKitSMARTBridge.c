#include "IOKitSMARTBridge.h"

#include <stdlib.h>
#include <string.h>

#ifdef __APPLE__

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/storage/ata/ATASMARTLib.h>

#if __has_include(<IOKit/storage/nvme/NVMeSMARTLibExternal.h>)
#include <IOKit/storage/nvme/NVMeSMARTLibExternal.h>
#else
// Fallback definitions matching Apple's NVMeSMARTLibExternal.h for older SDKs.
#ifndef kIOPropertyNVMeSMARTCapableKey
#define kIOPropertyNVMeSMARTCapableKey "NVMe SMART Capable"
#endif

#define kIONVMeSMARTUserClientTypeID CFUUIDGetConstantUUIDWithBytes(NULL, \
    0xAA, 0x0F, 0xA6, 0xF9, 0xC2, 0xD6, 0x45, 0x7F, \
    0xB1, 0x0B, 0x59, 0xA1, 0x32, 0x53, 0x29, 0x2F)

#define kIONVMeSMARTInterfaceID CFUUIDGetConstantUUIDWithBytes(NULL, \
    0xCC, 0xD1, 0xDB, 0x19, 0xFD, 0x9A, 0x4D, 0xAF, \
    0xBF, 0x95, 0x12, 0x45, 0x4B, 0x23, 0x0A, 0xB6)

#pragma pack(push, 1)
typedef struct NVMeSMARTData {
    uint8_t CRITICAL_WARNING;
    uint16_t TEMPERATURE;
    uint8_t AVAILABLE_SPARE;
    uint8_t AVAILABLE_SPARE_THRESHOLD;
    uint8_t PERCENTAGE_USED;
    uint8_t RESERVED1[26];
    uint64_t DATA_UNITS_READ[2];
    uint64_t DATA_UNITS_WRITTEN[2];
    uint64_t HOST_READ_COMMANDS[2];
    uint64_t HOST_WRITE_COMMANDS[2];
    uint64_t CONTROLLER_BUSY_TIME[2];
    uint64_t POWER_CYCLES[2];
    uint64_t POWER_ON_HOURS[2];
    uint64_t UNSAFE_SHUTDOWNS[2];
    uint64_t MEDIA_ERRORS[2];
    uint64_t NUM_ERROR_INFO_LOG_ENTRIES[2];
    uint8_t RESERVED2[320];
} NVMeSMARTData;
#pragma pack(pop)

typedef struct IONVMeSMARTInterface {
    IUNKNOWN_C_GUTS;
    UInt16 version;
    UInt16 revision;
    IOReturn (*SMARTReadData)(void *interface, NVMeSMARTData *data);
    IOReturn (*GetIdentifyData)(void *interface, void *data, uint32_t inNamespace);
    UInt64 reserved0;
    UInt64 reserved1;
    IOReturn (*GetLogPage)(void *interface, void *data, uint32_t inLogPageId, uint32_t inNumDWords);
} IONVMeSMARTInterface;
#endif

/// Checks whether an IORegistry entry exposes a `CFBoolean` property set to `true`.
static bool ds_service_has_boolean_property(io_registry_entry_t entry, CFStringRef key) {
    CFTypeRef value = IORegistryEntryCreateCFProperty(entry, key, kCFAllocatorDefault, 0);
    if (!value) {
        return false;
    }
    bool matches = (CFGetTypeID(value) == CFBooleanGetTypeID()) && CFBooleanGetValue((CFBooleanRef)value);
    CFRelease(value);
    return matches;
}

/// Finds the nearest service (self or ancestor in `kIOServicePlane`) that advertises `propertyKey == true`.
/// Caller must release the returned `io_service_t` with `IOObjectRelease`.
static io_service_t ds_find_smart_capable_service(const char *bsdName, CFStringRef propertyKey) {
    if (!bsdName || bsdName[0] == '\0') {
        return IO_OBJECT_NULL;
    }

    CFMutableDictionaryRef matching = IOBSDNameMatching(kIOMainPortDefault, 0, bsdName);
    if (!matching) {
        return IO_OBJECT_NULL;
    }

    io_service_t mediaService = IOServiceGetMatchingService(kIOMainPortDefault, matching);
    if (mediaService == IO_OBJECT_NULL) {
        return IO_OBJECT_NULL;
    }

    if (ds_service_has_boolean_property(mediaService, propertyKey)) {
        return mediaService;
    }

    io_iterator_t parentIterator = IO_OBJECT_NULL;
    kern_return_t kr = IORegistryEntryCreateIterator(
        mediaService,
        kIOServicePlane,
        kIORegistryIterateRecursively | kIORegistryIterateParents,
        &parentIterator
    );
    IOObjectRelease(mediaService);

    if (kr != KERN_SUCCESS || parentIterator == IO_OBJECT_NULL) {
        return IO_OBJECT_NULL;
    }

    io_service_t found = IO_OBJECT_NULL;
    io_registry_entry_t entry = IO_OBJECT_NULL;
    while ((entry = IOIteratorNext(parentIterator)) != IO_OBJECT_NULL) {
        if (ds_service_has_boolean_property(entry, propertyKey)) {
            found = entry;
            break;
        }
        IOObjectRelease(entry);
    }

    IOObjectRelease(parentIterator);
    return found;
}

/// Opens an IOKit SMART COM interface; caller must `Release(*outInterface)` and `IODestroyPlugInInterface(*outPlugIn)`.
static bool ds_open_smart_interface(
    const char *bsdName, CFStringRef capabilityKey, CFUUIDRef clientTypeID, CFUUIDRef interfaceID,
    IOCFPlugInInterface ***outPlugIn, void **outInterface
) {
    io_service_t smartService = ds_find_smart_capable_service(bsdName, capabilityKey);
    if (smartService == IO_OBJECT_NULL) return false;

    IOCFPlugInInterface **plugIn = NULL;
    SInt32 score = 0;
    kern_return_t kr = IOCreatePlugInInterfaceForService(smartService, clientTypeID, kIOCFPlugInInterfaceID, &plugIn, &score);
    IOObjectRelease(smartService);
    if (kr != KERN_SUCCESS || !plugIn) return false;

    void *interface = NULL;
    if ((*plugIn)->QueryInterface(plugIn, CFUUIDGetUUIDBytes(interfaceID), &interface) != S_OK || !interface) {
        IODestroyPlugInInterface(plugIn);
        return false;
    }

    *outPlugIn = plugIn;
    *outInterface = interface;
    return true;
}

bool ds_read_nvme_smart_for_bsd_name(const char *bsdName, DSNVMeSMARTResult *outResult) {
    if (!outResult) return false;
    memset(outResult, 0, sizeof(*outResult));

    IOCFPlugInInterface **plugInInterface = NULL;
    IONVMeSMARTInterface **smartInterface = NULL;
    if (!ds_open_smart_interface(bsdName, CFSTR(kIOPropertyNVMeSMARTCapableKey), kIONVMeSMARTUserClientTypeID,
                                 kIONVMeSMARTInterfaceID, &plugInInterface, (void **)&smartInterface)) {
        return false;
    }

    bool success = false;
    // Heap-allocate the 512-byte buffer to ensure clean wiring in kernel calls.
    NVMeSMARTData *smartData = (NVMeSMARTData *)calloc(1, sizeof(NVMeSMARTData));
    if (smartData) {
        if ((*smartInterface)->SMARTReadData(smartInterface, smartData) == kIOReturnSuccess) {
            outResult->valid = true;
            outResult->criticalWarning = smartData->CRITICAL_WARNING;
            if (smartData->TEMPERATURE >= 223 && smartData->TEMPERATURE <= 423) {
                outResult->hasTemperature = true;
                outResult->temperatureCelsius = (int32_t)smartData->TEMPERATURE - 273;
            }
            outResult->availableSpare = smartData->AVAILABLE_SPARE;
            outResult->percentageUsed = smartData->PERCENTAGE_USED;
            outResult->dataUnitsReadLow = smartData->DATA_UNITS_READ[0];
            outResult->dataUnitsReadHigh = smartData->DATA_UNITS_READ[1];
            outResult->dataUnitsWrittenLow = smartData->DATA_UNITS_WRITTEN[0];
            outResult->dataUnitsWrittenHigh = smartData->DATA_UNITS_WRITTEN[1];
            outResult->powerCyclesLow = smartData->POWER_CYCLES[0];
            outResult->powerOnHoursLow = smartData->POWER_ON_HOURS[0];
            outResult->unsafeShutdownsLow = smartData->UNSAFE_SHUTDOWNS[0];
            outResult->mediaErrorsLow = smartData->MEDIA_ERRORS[0];
            success = true;
        }
        free(smartData);
    }

    (*smartInterface)->Release(smartInterface);
    IODestroyPlugInInterface(plugInInterface);
    return success;
}

/// Decodes a 48-bit little-endian raw ATA SMART attribute counter.
static uint64_t ds_read_le48(const uint8_t *bytes) {
    return ((uint64_t)bytes[0]) |
           ((uint64_t)bytes[1] << 8) |
           ((uint64_t)bytes[2] << 16) |
           ((uint64_t)bytes[3] << 24) |
           ((uint64_t)bytes[4] << 32) |
           ((uint64_t)bytes[5] << 40);
}

bool ds_read_ata_smart_for_bsd_name(const char *bsdName, DSATASMARTResult *outResult) {
    if (!outResult) return false;
    memset(outResult, 0, sizeof(*outResult));

    IOCFPlugInInterface **plugInInterface = NULL;
    IOATASMARTInterface **smartInterface = NULL;
    if (!ds_open_smart_interface(bsdName, CFSTR(kIOPropertySMARTCapableKey), kIOATASMARTUserClientTypeID,
                                 kIOATASMARTInterfaceID, &plugInInterface, (void **)&smartInterface)) {
        return false;
    }

    bool success = false;
    (*smartInterface)->SMARTEnableDisableOperations(smartInterface, true);

    ATASMARTData *ataData = (ATASMARTData *)calloc(1, sizeof(ATASMARTData));
    if (ataData) {
        if ((*smartInterface)->SMARTReadData(smartInterface, ataData) == kIOReturnSuccess) {
            // Standard ATA-8 SMART Read Data 512-byte layout:
            // Bytes 0..1: revision, Bytes 2..361: 30 attribute entries × 12 bytes each.
            const uint8_t *sector = (const uint8_t *)ataData;
            outResult->valid = true;

            for (int i = 0; i < 30; i++) {
                const uint8_t *attr = sector + 2 + (i * 12);
                uint8_t attrId = attr[0];
                if (attrId == 0) {
                    continue;
                }
                uint8_t currentValue = attr[3];
                uint64_t raw48 = ds_read_le48(attr + 5);

                switch (attrId) {
                    case 9: // Power-On Hours
                        outResult->hasPowerOnHours = true;
                        outResult->powerOnHours = raw48 & 0xFFFFFFFFULL;
                        break;
                    case 12: // Power Cycle Count
                        outResult->hasPowerCycles = true;
                        outResult->powerCycles = raw48;
                        break;
                    case 177: // Wear Leveling Count (normalized remaining life)
                    case 231: // SSD Life Left (normalized remaining life)
                    case 233: // Media Wearout Indicator (normalized remaining life)
                        if (!outResult->hasPercentageUsed && currentValue <= 100) {
                            outResult->hasPercentageUsed = true;
                            outResult->percentageUsed = 100 - (int32_t)currentValue;
                        }
                        break;
                    case 187: // Reported Uncorrectable Errors
                    case 198: // Offline Uncorrectable Sector Count
                        outResult->hasMediaErrors = true;
                        outResult->mediaErrors += raw48;
                        break;
                    case 190: // Airflow Temperature
                    case 194: // Temperature Celsius
                        if (!outResult->hasTemperature || attrId == 194) {
                            int32_t temp = (int32_t)(attr[5]);
                            if (temp > 0 && temp < 120) {
                                outResult->hasTemperature = true;
                                outResult->temperatureCelsius = temp;
                            }
                        }
                        break;
                    case 241: // Total LBAs Written
                        outResult->hasTotalLBAsWritten = true;
                        outResult->totalLBAsWritten = raw48;
                        break;
                    default:
                        break;
                }
            }
            success = true;
        }
        free(ataData);
    }

    (*smartInterface)->Release(smartInterface);
    IODestroyPlugInInterface(plugInInterface);
    return success;
}

#else

bool ds_read_nvme_smart_for_bsd_name(const char *bsdName, DSNVMeSMARTResult *outResult) {
    (void)bsdName;
    if (outResult) {
        memset(outResult, 0, sizeof(*outResult));
    }
    return false;
}

bool ds_read_ata_smart_for_bsd_name(const char *bsdName, DSATASMARTResult *outResult) {
    (void)bsdName;
    if (outResult) {
        memset(outResult, 0, sizeof(*outResult));
    }
    return false;
}

#endif
