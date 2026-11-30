import Foundation

public enum CPUArchitecture: String, Codable, Sendable {
    case appleSilicon
    case intel
    case unknown

    public var localizedName: String { L10n.string("arch.\(rawValue)") }
}

/// Variante de um SoC Apple Silicon.
public enum ChipVariant: String, Codable, Sendable {
    case base, pro, max, ultra
}

/// Família Apple Silicon detetada (ex.: M4 Pro → geração 4, variante pro).
public struct AppleSiliconChip: Codable, Sendable, Hashable {
    public var generation: Int
    public var variant: ChipVariant
    public init(generation: Int, variant: ChipVariant) {
        self.generation = generation
        self.variant = variant
    }

    /// Interpreta a cadeia `machdep.cpu.brand_string` (ex.: "Apple M4 Pro").
    public static func parse(brand: String) -> AppleSiliconChip? {
        let parts = brand.split(separator: " ").map(String.init)
        guard let mIndex = parts.firstIndex(where: { $0.count >= 2 && $0.hasPrefix("M") && Int($0.dropFirst()) != nil }),
              let gen = Int(parts[mIndex].dropFirst()) else { return nil }
        var variant = ChipVariant.base
        if mIndex + 1 < parts.count {
            switch parts[mIndex + 1].lowercased() {
            case "pro": variant = .pro
            case "max": variant = .max
            case "ultra": variant = .ultra
            default: break
            }
        }
        return AppleSiliconChip(generation: gen, variant: variant)
    }
}

/// Identificação do computador e capacidades de monitorização.
public struct HardwareProfile: Codable, Sendable, Equatable {
    public var modelName: String
    public var modelIdentifier: String
    public var chipName: String
    public var architecture: CPUArchitecture
    public var appleSiliconChip: AppleSiliconChip?
    /// Arquitetura do processo em execução (arm64 / x86_64).
    public var processArchitecture: String
    /// Verdadeiro se o processo corre traduzido pelo Rosetta 2.
    public var isTranslated: Bool
    public var osVersion: String
    public var osBuild: String
    public var memoryBytes: UInt64
    public var physicalCores: Int
    public var logicalCores: Int
    public var performanceCores: Int?
    public var efficiencyCores: Int?
    public var hasBattery: Bool
    public var isPortable: Bool

    public init(modelName: String, modelIdentifier: String, chipName: String,
                architecture: CPUArchitecture, appleSiliconChip: AppleSiliconChip?,
                processArchitecture: String, isTranslated: Bool, osVersion: String, osBuild: String,
                memoryBytes: UInt64, physicalCores: Int, logicalCores: Int,
                performanceCores: Int?, efficiencyCores: Int?, hasBattery: Bool, isPortable: Bool) {
        self.modelName = modelName
        self.modelIdentifier = modelIdentifier
        self.chipName = chipName
        self.architecture = architecture
        self.appleSiliconChip = appleSiliconChip
        self.processArchitecture = processArchitecture
        self.isTranslated = isTranslated
        self.osVersion = osVersion
        self.osBuild = osBuild
        self.memoryBytes = memoryBytes
        self.physicalCores = physicalCores
        self.logicalCores = logicalCores
        self.performanceCores = performanceCores
        self.efficiencyCores = efficiencyCores
        self.hasBattery = hasBattery
        self.isPortable = isPortable
    }

    public var memoryDescription: String {
        let gb = Double(memoryBytes) / 1_073_741_824
        return String(format: "%.0f GB", gb)
    }

    public static let unknown = HardwareProfile(
        modelName: "Mac", modelIdentifier: "?", chipName: "?", architecture: .unknown,
        appleSiliconChip: nil, processArchitecture: "?", isTranslated: false, osVersion: "?",
        osBuild: "?", memoryBytes: 0, physicalCores: 0, logicalCores: 0, performanceCores: nil,
        efficiencyCores: nil, hasBattery: false, isPortable: false)
}
