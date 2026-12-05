import Foundation

/// Resolves an SSD's rated or estimated endurance ceiling (in TBW).
///
/// Lookup order:
/// 1. Official manufacturer-published TBW ratings by model family × capacity.
/// 2. Wear-inferred TBW (`currentTBW / (percentageUsed / 100)`) once wear is >= 2% and TBW >= 1 TB.
/// 3. Conservative SSD capacity heuristic (800 TBW/TB for Apple internal TLC SSDs whose specs are
///    unpublished; 600 TBW/TB for other unknown drives).
public struct EnduranceDatabase: Sendable {
    private static let officialRatedRules: [(pattern: String, tbwPerTB: Double)] = [
        // Western Digital
        ("SN850X", 600), ("SN850", 600), ("SN770", 600),
        // Samsung
        ("990 PRO", 600), ("980 PRO", 600), ("970 EVO", 600), ("870 EVO", 600),
        // Crucial
        ("T700", 600), ("T500", 600), ("P5 PLUS", 600), ("P3 PLUS", 220),
        // SK hynix / Solidigm / Sabrent / Kingston
        ("P41", 750), ("P44 PRO", 600), ("KC3000", 800), ("ROCKET 4", 700)
    ]

    public init() {}

    /// Estimates the rated TBW ceiling and returns both the value and its provenance.
    public func resolveRatedTBW(
        for disk: DiskDescriptor,
        telemetry: SMARTTelemetry
    ) -> (tbw: Double, source: EnduranceSource) {
        let capacityTB = max(0.125, disk.capacityTerabytes)
        let normalizedModel = disk.modelName.uppercased()

        // 1. Official manufacturer-published TBW rating lookup
        for rule in Self.officialRatedRules where normalizedModel.contains(rule.pattern) {
            let scaled = (rule.tbwPerTB * capacityTB).rounded()
            return (max(50, scaled), .ratedDatabase)
        }

        // 2. Infer directly from drive firmware wear counter once meaningful wear exists
        if let pctUsed = telemetry.percentageUsed,
           pctUsed >= 2,
           let currentTBW = telemetry.terabytesWritten,
           currentTBW >= 1.0 {
            let inferred = currentTBW / (Double(pctUsed) / 100.0)
            if inferred.isFinite && inferred >= 50 && inferred <= 100_000 {
                return (inferred.rounded(), .inferredFromWear)
            }
        }

        // 3. Conservative capacity estimate (Apple doesn't publish official TBW specs)
        let tbwPerTB = normalizedModel.contains("APPLE SSD") ? 800.0 : 600.0
        let fallback = max(150, (tbwPerTB * capacityTB).rounded())
        return (fallback, .capacityHeuristic)
    }
}
