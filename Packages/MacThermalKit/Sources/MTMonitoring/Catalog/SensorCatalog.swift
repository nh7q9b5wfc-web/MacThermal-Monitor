import Foundation
import MTCore

/// Entrada do catálogo de chaves SMC conhecidas.
public struct CatalogEntry: Sendable, Hashable {
    public var key: String
    public var category: SensorCategory
    /// Chave de localização do nome; pode conter `%d` para o índice.
    public var nameKey: String
    public var index: Int?
    public var aggregate: Bool
    public var note: String?
    public var inactiveSentinel: Double?

    public init(_ key: String, _ category: SensorCategory, _ nameKey: String, index: Int? = nil,
                aggregate: Bool = false, note: String? = nil, inactiveSentinel: Double? = nil) {
        self.key = key
        self.category = category
        self.nameKey = nameKey
        self.index = index
        self.aggregate = aggregate
        self.note = note
        self.inactiveSentinel = inactiveSentinel
    }

    public var localizedName: String {
        if let index { return L10n.format(nameKey, index) }
        return L10n.string(nameKey)
    }
}

/// Catálogo documentado de sensores (ver SENSOR_DATABASE.md).
///
/// Fontes: catálogo público do projeto Stats (MIT, factual — chaves e nomes), documentação
/// VirtualSMC (SMCSensorKeys.txt) e validação física própria no Mac mini M4 Pro (Mac16,11)
/// através de testes de carga de CPU e GPU (Docs/Research/phase1_*).
///
/// As chaves SMC são reutilizadas entre gerações com significados diferentes, pelo que a
/// seleção é SEMPRE feita pela geração do chip detetada.
public enum SensorCatalog {

    // MARK: Apple Silicon

    static func pCores(_ keys: [String]) -> [CatalogEntry] {
        keys.enumerated().map { CatalogEntry($1, .cpuPerformance, "sensor.cpuP.n", index: $0 + 1, aggregate: true) }
    }
    static func eCores(_ keys: [String]) -> [CatalogEntry] {
        keys.enumerated().map { CatalogEntry($1, .cpuEfficiency, "sensor.cpuE.n", index: $0 + 1, aggregate: true) }
    }
    static func gpu(_ keys: [String]) -> [CatalogEntry] {
        keys.enumerated().map { CatalogEntry($1, .gpu, "sensor.gpu.n", index: $0 + 1, aggregate: true) }
    }
    static func memory(_ keys: [String]) -> [CatalogEntry] {
        keys.enumerated().map { CatalogEntry($1, .memory, "sensor.memory.n", index: $0 + 1, aggregate: true) }
    }

    /// Chaves comuns a todas as gerações Apple Silicon.
    static let appleSiliconCommon: [CatalogEntry] = [
        CatalogEntry("TH0x", .storage, "sensor.ssd.nand", aggregate: true),
        CatalogEntry("TB1T", .battery, "sensor.battery.n", index: 1, aggregate: true),
        CatalogEntry("TB2T", .battery, "sensor.battery.n", index: 2, aggregate: true),
        CatalogEntry("TW0P", .wireless, "sensor.wireless"),
        CatalogEntry("TaLP", .airflow, "sensor.airflow.left"),
        CatalogEntry("TaRF", .airflow, "sensor.airflow.right"),
    ]

    static func appleSilicon(generation: Int, variant: ChipVariant) -> [CatalogEntry] {
        var list: [CatalogEntry]
        switch generation {
        case 1:
            list = eCores(["Tp09", "Tp0T"])
                + pCores(["Tp01", "Tp05", "Tp0D", "Tp0H", "Tp0L", "Tp0P", "Tp0X", "Tp0b"])
                + gpu(["Tg05", "Tg0D", "Tg0L", "Tg0T"])
                + memory(["Tm02", "Tm06", "Tm08", "Tm09"])
        case 2:
            list = eCores(["Tp1h", "Tp1t", "Tp1p", "Tp1l"])
                + pCores(["Tp01", "Tp05", "Tp09", "Tp0D", "Tp0X", "Tp0b", "Tp0f", "Tp0j"])
                + gpu(["Tg0f", "Tg0j"])
        case 3:
            list = eCores(["Te05", "Te0L", "Te0P", "Te0S"])
                + pCores(["Tf04", "Tf09", "Tf0A", "Tf0B", "Tf0D", "Tf0E", "Tf44", "Tf49", "Tf4A", "Tf4B", "Tf4D", "Tf4E"])
                + gpu(["Tf14", "Tf18", "Tf19", "Tf1A", "Tf24", "Tf28", "Tf29", "Tf2A"])
        case 4:
            let gpuKeys = (variant == .base ? ["Tg0G", "Tg0H"] : ["Tg1U", "Tg1k"])
                + ["Tg0K", "Tg0L", "Tg0d", "Tg0e", "Tg0j", "Tg0k"]
            // M4: em repouso, as chaves dos núcleos P devolvem exatamente 40,0 °C (núcleo inativo),
            // observado no M4 Pro — ver SENSOR_DATABASE.md.
            list = eCores(["Te05", "Te0S", "Te09", "Te0H"])
                + pCores(["Tp01", "Tp05", "Tp09", "Tp0D", "Tp0V", "Tp0Y", "Tp0b", "Tp0e"]).map {
                    var e = $0
                    e.inactiveSentinel = 40.0
                    e.note = "sensor.note.m4Floor"
                    return e
                }
                + gpu(gpuKeys)
                + memory(["Tm0p", "Tm1p", "Tm2p"])
        case 5:
            // Geração M5: chaves do catálogo de referência, NÃO validadas fisicamente.
            list = pCores(["Tp00", "Tp04", "Tp08", "Tp0C", "Tp0G", "Tp0K", "Tp0O", "Tp0R", "Tp0U",
                           "Tp0X", "Tp0a", "Tp0d", "Tp0g", "Tp0j", "Tp0m", "Tp0p", "Tp0u", "Tp0y"])
                + gpu(["Tg0U", "Tg0X", "Tg0d", "Tg0g", "Tg0j", "Tg1Y", "Tg1c", "Tg1g"])
        default:
            list = []
        }
        return list + appleSiliconCommon
    }

    /// Chaves fisicamente validadas no Mac mini M4 Pro (Mac16,11) por testes de carga
    /// (resposta térmica sob carga de CPU / GPU). Ver Docs/Research/phase1_*_load_M4Pro.txt.
    static let validatedM4Pro: Set<String> = [
        "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0Y", "Tp0b", "Tp0e", "Te05", "Te0S",
        "Tg1U", "Tg1k", "Tg0K", "Tg0L", "Tg0d", "Tg0e", "Tg0j", "Tg0k",
    ]

    // MARK: Intel

    static let intel: [CatalogEntry] = {
        var l: [CatalogEntry] = [
            CatalogEntry("TCAD", .cpu, "sensor.cpu.package"),
            CatalogEntry("TC0D", .cpu, "sensor.cpu.diode"),
            CatalogEntry("TC0E", .cpu, "sensor.cpu.diodeVirtual"),
            CatalogEntry("TC0F", .cpu, "sensor.cpu.diodeFiltered"),
            CatalogEntry("TC0P", .cpu, "sensor.cpu.proximity"),
            CatalogEntry("TC0H", .heatsink, "sensor.cpu.heatsink"),
            CatalogEntry("TCAC", .cpu, "sensor.cpu.dieA", aggregate: true),
            CatalogEntry("TCBC", .cpu, "sensor.cpu.dieB", aggregate: true),
            CatalogEntry("TCGC", .gpu, "sensor.gpu.intel", aggregate: true),
            CatalogEntry("TG0D", .gpu, "sensor.gpu.diode", aggregate: true),
            CatalogEntry("TGDD", .gpu, "sensor.gpu.discrete", aggregate: true),
            CatalogEntry("TG0P", .gpu, "sensor.gpu.proximity"),
            CatalogEntry("TG0H", .heatsink, "sensor.gpu.heatsink"),
            CatalogEntry("TA0P", .airflow, "sensor.ambient.n", index: 1),
            CatalogEntry("TA1P", .airflow, "sensor.ambient.n", index: 2),
            CatalogEntry("Tm0P", .logicBoard, "sensor.mainboard"),
            CatalogEntry("TPCD", .logicBoard, "sensor.pch"),
            CatalogEntry("TN0D", .logicBoard, "sensor.northbridge.diode"),
            CatalogEntry("TN0P", .logicBoard, "sensor.northbridge.proximity"),
            CatalogEntry("Tp0P", .powerSupply, "sensor.powerSupply"),
            CatalogEntry("TB0T", .battery, "sensor.battery.n", index: 0, aggregate: true),
            CatalogEntry("TB1T", .battery, "sensor.battery.n", index: 1, aggregate: true),
            CatalogEntry("TB2T", .battery, "sensor.battery.n", index: 2, aggregate: true),
            CatalogEntry("TW0P", .wireless, "sensor.wireless"),
            CatalogEntry("TL0P", .display, "sensor.display"),
            CatalogEntry("TTLD", .thunderbolt, "sensor.thunderbolt.left"),
            CatalogEntry("TTRD", .thunderbolt, "sensor.thunderbolt.right"),
            CatalogEntry("TM0P", .memory, "sensor.memory.proximity", aggregate: true),
            CatalogEntry("TM0S", .memory, "sensor.memory.slot", aggregate: true),
            CatalogEntry("TH0P", .storage, "sensor.storage.n", index: 1, aggregate: true),
        ]
        // Núcleos: TC1C…TC9C, TCAC… (o índice segue o dígito hexadecimal).
        for i in 0..<16 {
            let h = String(i, radix: 16, uppercase: true)
            l.append(CatalogEntry("TC\(h)C", .cpu, "sensor.cpu.core.n", index: i, aggregate: true))
            l.append(CatalogEntry("TC\(h)c", .cpu, "sensor.cpu.core.n", index: i, aggregate: true))
        }
        for i in 0..<4 {
            l.append(CatalogEntry("TI\(i)P", .thunderbolt, "sensor.thunderbolt.n", index: i + 1))
            l.append(CatalogEntry("Th\(i)H", .heatsink, "sensor.heatpipe.n", index: i + 1))
            l.append(CatalogEntry("TMA\(i + 1)", .memory, "sensor.memory.slotA.n", index: i + 1, aggregate: true))
            l.append(CatalogEntry("TMB\(i + 1)", .memory, "sensor.memory.slotB.n", index: i + 1, aggregate: true))
        }
        for c in ["A", "B", "C"] {
            l.append(CatalogEntry("TH0\(c)", .storage, "sensor.storage.letter.\(c)", aggregate: true))
        }
        // Intel: os núcleos "TCxC" e "TCAC/TCBC" coincidem para i=10/11 (hex A/B); manter o primeiro.
        var seen = Set<String>()
        return l.filter { seen.insert($0.key).inserted }
    }()

    // MARK: Consulta

    /// Entradas aplicáveis ao hardware indicado, indexadas pela chave SMC.
    public static func smcEntries(for profile: HardwareProfile) -> [String: CatalogEntry] {
        let list: [CatalogEntry]
        switch profile.architecture {
        case .appleSilicon:
            if let chip = profile.appleSiliconChip {
                list = appleSilicon(generation: chip.generation, variant: chip.variant)
            } else {
                list = appleSiliconCommon
            }
        case .intel:
            list = intel
        case .unknown:
            list = []
        }
        var dict: [String: CatalogEntry] = [:]
        for e in list where dict[e.key] == nil { dict[e.key] = e }
        return dict
    }

    /// Confiança de uma entrada do catálogo para o hardware atual.
    public static func confidence(for key: String, profile: HardwareProfile) -> SensorConfidence {
        if let chip = profile.appleSiliconChip, chip.generation == 4, chip.variant == .pro,
           validatedM4Pro.contains(key) {
            return .validated
        }
        return .catalog
    }

    /// Para chaves fora do catálogo em Apple Silicon: categoria inferida pelo prefixo.
    /// Nunca entra em médias e só é apresentada se o utilizador o pedir.
    public static func inferredCategory(forUnknownKey key: String, architecture: CPUArchitecture) -> SensorCategory? {
        guard architecture == .appleSilicon, key.count == 4 else { return nil }
        let p = String(key.prefix(2))
        switch p {
        case "Tp", "Te": return .cpu
        case "Tg": return .gpu
        case "Tm": return .memory
        default: return nil
        }
    }

    // MARK: Serviços HID (nomes atribuídos pela Apple)

    public struct HIDClassification: Sendable {
        public var category: SensorCategory
        public var nameKey: String
        public var index: Int?
        public var aggregate: Bool
    }

    public enum HIDResult: Sendable {
        case known(HIDClassification)
        /// Excluído deliberadamente (ex.: referência de calibração "PMU tcal").
        case excluded
        case unknown
    }

    /// Classifica um serviço HID pelo nome publicado pela Apple.
    public static func classifyHID(name: String) -> HIDResult {
        func trailingNumber(_ s: String) -> Int? {
            let digits = s.reversed().prefix { $0.isNumber }
            return digits.isEmpty ? nil : Int(String(digits.reversed()))
        }
        let n = trailingNumber(name)
        let rules: [(String, SensorCategory, String, Bool)] = [
            ("pACC MTR Temp Sensor", .cpuPerformance, "sensor.hid.pacc.n", true),
            ("eACC MTR Temp Sensor", .cpuEfficiency, "sensor.hid.eacc.n", true),
            ("GPU MTR Temp Sensor", .gpu, "sensor.hid.gpu.n", true),
            ("SOC MTR Temp Sensor", .soc, "sensor.hid.soc.n", true),
            ("ANE MTR Temp Sensor", .neuralEngine, "sensor.hid.ane.n", true),
            ("ISP MTR Temp Sensor", .soc, "sensor.hid.isp.n", false),
            ("PMGR SOC Die Temp Sensor", .soc, "sensor.hid.pmgr.n", true),
            ("PMU tdie", .soc, "sensor.hid.tdie.n", true),
            ("PMU tdev", .logicBoard, "sensor.hid.tdev.n", false),
            ("NAND CH", .storage, "sensor.hid.nand.n", true),
        ]
        if name.hasPrefix("PMU tcal") { return .excluded }
        if name.lowercased().contains("gas gauge battery") {
            return .known(HIDClassification(category: .battery, nameKey: "sensor.hid.battery", index: nil, aggregate: true))
        }
        for (prefix, cat, key, agg) in rules where name.hasPrefix(prefix) {
            // "NAND CH0 temp": o índice está no meio do nome.
            var idx = n
            if prefix == "NAND CH" {
                idx = Int(String(name.dropFirst(prefix.count).prefix { $0.isNumber }))
            }
            return .known(HIDClassification(category: cat, nameKey: key, index: idx, aggregate: agg))
        }
        return .unknown
    }
}
