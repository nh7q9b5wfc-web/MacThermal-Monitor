import Foundation

// MARK: - Identificação

/// Identificador estável de um sensor (persistido em preferências e histórico).
///
/// Convenções:
/// - `smc.<chave>`          — chave SMC (ex.: `smc.Tp01`)
/// - `hid.<nome>#<n>`       — serviço IOHID de temperatura (ex.: `hid.PMU tdie1#2`)
/// - `battery.gauge`        — temperatura do controlador da bateria (IORegistry)
/// - `fan.<n>`              — velocidade atual da ventoinha n (0-based)
/// - `derived.<cat>.<agg>`  — valor calculado (média/máximo) de uma categoria
public struct SensorID: RawRepresentable, Hashable, Codable, Sendable, Comparable,
                        ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ raw: String) { self.rawValue = raw }
    public init(stringLiteral value: String) { self.rawValue = value }
    public var description: String { rawValue }
    public static func < (lhs: SensorID, rhs: SensorID) -> Bool { lhs.rawValue < rhs.rawValue }

    public init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(rawValue)
    }

    public static func smc(_ key: String) -> SensorID { SensorID("smc.\(key)") }
    public static func fan(_ index: Int) -> SensorID { SensorID("fan.\(index)") }
    public static func derived(_ category: SensorCategory, _ aggregation: Aggregation) -> SensorID {
        SensorID("derived.\(category.rawValue).\(aggregation.rawValue)")
    }
    public static let batteryGauge = SensorID("battery.gauge")

    public var isDerived: Bool { rawValue.hasPrefix("derived.") }
    public var isFan: Bool { rawValue.hasPrefix("fan.") }
}

// MARK: - Classificação

public enum SensorKind: String, Codable, Sendable {
    case temperature
    case fanSpeed
}

/// Origem técnica da leitura.
public enum SensorSource: String, Codable, Sendable {
    case smc        // AppleSMC (IOKit user client) — interface não documentada
    case hid        // IOHIDEventSystemClient — interface privada (apenas Apple Silicon)
    case battery    // AppleSmartBattery no IORegistry
    case derived    // calculado pela aplicação (média / máximo)
}

/// Grau de fundamentação técnica da identificação de um sensor.
public enum SensorConfidence: String, Codable, Sendable, CaseIterable {
    /// Chave do catálogo cuja resposta térmica foi validada fisicamente neste tipo de hardware.
    case validated
    /// Chave presente no catálogo de referência, sem validação física própria neste modelo.
    case catalog
    /// Nome descritivo atribuído pela própria Apple (ex.: serviços IOHID "NAND CH0 temp").
    case systemNamed
    /// Categoria inferida apenas pelo prefixo da chave; não entra em médias.
    case inferred
    /// Sensor detetado sem identificação; mostrado apenas com o identificador técnico.
    case unidentified

    public var localizedName: String { L10n.string("confidence.\(rawValue)") }
}

/// Indica se o valor foi medido diretamente ou calculado.
public enum Aggregation: String, Codable, Sendable {
    case measured
    case average = "avg"
    case maximum = "max"

    public var localizedName: String { L10n.string("aggregation.\(rawValue)") }
}

public enum SensorCategory: String, Codable, Sendable, CaseIterable, Comparable {
    case cpu
    case cpuPerformance
    case cpuEfficiency
    case gpu
    case soc
    case neuralEngine
    case memory
    case storage
    case battery
    case wireless
    case thunderbolt
    case logicBoard
    case powerDelivery
    case powerSupply
    case airflow
    case heatsink
    case display
    case fan
    case unidentified

    public var localizedName: String { L10n.string("category.\(rawValue)") }

    /// SF Symbol (com alternativas compatíveis com macOS 13).
    public var symbolName: String {
        switch self {
        case .cpu, .cpuPerformance, .cpuEfficiency: return "cpu"
        case .gpu: return "square.stack.3d.up"
        case .soc: return "square.grid.3x3"
        case .neuralEngine: return "brain.head.profile"
        case .memory: return "memorychip"
        case .storage: return "internaldrive"
        case .battery: return "battery.75"
        case .wireless: return "wifi"
        case .thunderbolt: return "bolt.horizontal"
        case .logicBoard: return "rectangle.connected.to.line.below"
        case .powerDelivery: return "bolt"
        case .powerSupply: return "powerplug"
        case .airflow: return "wind"
        case .heatsink: return "thermometer.medium"
        case .display: return "display"
        case .fan: return "fan"
        case .unidentified: return "questionmark.circle"
        }
    }

    /// Ordem de apresentação.
    public var order: Int { Self.allCases.firstIndex(of: self) ?? 99 }
    public static func < (lhs: SensorCategory, rhs: SensorCategory) -> Bool { lhs.order < rhs.order }

    /// Categoria-mãe usada nos agregados da CPU (P e E contam para "CPU").
    public var aggregateParent: SensorCategory {
        switch self {
        case .cpuPerformance, .cpuEfficiency: return .cpu
        default: return self
        }
    }
}

// MARK: - Descritor

public struct SensorDescriptor: Identifiable, Hashable, Codable, Sendable {
    public var id: SensorID
    public var kind: SensorKind
    public var source: SensorSource
    public var category: SensorCategory
    /// Nome localizado para apresentação.
    public var name: String
    /// Identificador técnico (chave SMC, nome do serviço IOHID, etc.).
    public var technicalKey: String
    /// Tipo de dados de origem (ex.: "flt ", "sp78", "fpe2"), quando aplicável.
    public var dataType: String?
    public var confidence: SensorConfidence
    public var aggregation: Aggregation
    /// Se o sensor participa nas médias/máximos da categoria.
    public var includeInAggregates: Bool
    /// Ordem dentro da categoria.
    public var sortIndex: Int
    /// Nota técnica opcional (limitações conhecidas).
    public var note: String?
    /// Valor exato que o sensor reporta quando está inativo (ex.: 40,0 °C nos núcleos P do M4 Pro
    /// em repouso). Tratado como "inativo" e não como temperatura.
    public var inactiveSentinel: Double?
    /// Limite inferior de plausibilidade (°C). Abaixo dele a leitura é considerada inativa/inválida.
    public var minimumPlausible: Double?

    public init(id: SensorID, kind: SensorKind = .temperature, source: SensorSource,
                category: SensorCategory, name: String, technicalKey: String,
                dataType: String? = nil, confidence: SensorConfidence,
                aggregation: Aggregation = .measured, includeInAggregates: Bool = false,
                sortIndex: Int = 0, note: String? = nil, inactiveSentinel: Double? = nil,
                minimumPlausible: Double? = nil) {
        self.id = id
        self.kind = kind
        self.source = source
        self.category = category
        self.name = name
        self.technicalKey = technicalKey
        self.dataType = dataType
        self.confidence = confidence
        self.aggregation = aggregation
        self.includeInAggregates = includeInAggregates
        self.sortIndex = sortIndex
        self.note = note
        self.inactiveSentinel = inactiveSentinel
        self.minimumPlausible = minimumPlausible ?? Self.defaultMinimumPlausible(for: category, kind: kind)
    }

    /// Sensores de die (CPU, GPU, SoC, Neural Engine) não podem estar abaixo de ~10 °C num Mac em
    /// funcionamento; valores inferiores observados no M4 Pro (0–2,3 °C) correspondem a núcleos
    /// desligados. Outras categorias (ex.: entrada de ar) não têm este limite.
    public static func defaultMinimumPlausible(for category: SensorCategory, kind: SensorKind) -> Double? {
        guard kind == .temperature else { return nil }
        switch category {
        case .cpu, .cpuPerformance, .cpuEfficiency, .gpu, .soc, .neuralEngine: return 10
        default: return nil
        }
    }

    public var unitSymbol: String { kind == .fanSpeed ? "RPM" : "°C" }
}

// MARK: - Leituras

public enum ReadingStatus: String, Codable, Sendable {
    /// Valor válido e atual.
    case ok
    /// Sensor existe mas não devolveu valor (ex.: núcleo desligado / power-gated).
    case unavailable
    /// Valor fora dos limites físicos plausíveis — rejeitado.
    case invalid
    /// Último valor válido, mas a leitura atual falhou (dados desatualizados).
    case stale
    /// Falha de comunicação persistente com a fonte.
    case communicationError

    public var localizedName: String { L10n.string("status.\(rawValue)") }
    public var hasUsableValue: Bool { self == .ok || self == .stale }
}

public struct SensorReading: Sendable, Equatable {
    public var value: Double?
    public var status: ReadingStatus
    /// Momento em que o valor foi efetivamente obtido (para leituras desatualizadas é o da última leitura válida).
    public var timestamp: Date

    public init(value: Double?, status: ReadingStatus, timestamp: Date) {
        self.value = value
        self.status = status
        self.timestamp = timestamp
    }

    public static func ok(_ v: Double, at t: Date) -> SensorReading { .init(value: v, status: .ok, timestamp: t) }
    public static func missing(_ s: ReadingStatus, at t: Date) -> SensorReading { .init(value: nil, status: s, timestamp: t) }

    /// Valor utilizável (atual ou desatualizado).
    public var usableValue: Double? { status.hasUsableValue ? value : nil }
}

// MARK: - Ventoinhas

public enum FanStatus: String, Codable, Sendable {
    case running
    case stopped
    case unavailable
    case communicationError

    public var localizedName: String { L10n.string("fan.status.\(rawValue)") }
}

public struct FanDescriptor: Identifiable, Hashable, Codable, Sendable {
    public var index: Int
    public var name: String
    public var technicalName: String?
    public var id: SensorID { .fan(index) }
    public init(index: Int, name: String, technicalName: String? = nil) {
        self.index = index
        self.name = name
        self.technicalName = technicalName
    }
}

public struct FanReading: Sendable, Equatable, Identifiable {
    public var index: Int
    public var actual: Double?
    public var minimum: Double?
    public var maximum: Double?
    public var target: Double?
    /// Modo reportado pelo SMC (0 = automático). Apenas informativo — nunca alterado.
    public var mode: Int?
    public var status: FanStatus
    public var id: Int { index }

    public init(index: Int, actual: Double?, minimum: Double?, maximum: Double?,
                target: Double?, mode: Int?, status: FanStatus) {
        self.index = index
        self.actual = actual
        self.minimum = minimum
        self.maximum = maximum
        self.target = target
        self.mode = mode
        self.status = status
    }

    /// Percentagem da velocidade máxima (0–100), quando ambos os valores existem.
    public var percentOfMaximum: Double? {
        guard let a = actual, let m = maximum, m > 0 else { return nil }
        return min(max(a / m * 100, 0), 100)
    }
}

/// Situação global de ventilação do computador.
public enum FanAvailability: String, Codable, Sendable {
    /// Ventoinhas detetadas.
    case present
    /// O SMC declara zero ventoinhas (refrigeração passiva).
    case noFans
    /// Não foi possível determinar (SMC inacessível).
    case unknown
}
