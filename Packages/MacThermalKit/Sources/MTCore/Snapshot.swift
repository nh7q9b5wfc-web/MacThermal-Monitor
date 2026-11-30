import Foundation

/// Estado térmico global comunicado pelo macOS (`ProcessInfo.thermalState`).
/// NÃO é uma medição de temperatura: indica a pressão térmica avaliada pelo sistema.
public enum ThermalPressure: Int, Codable, Sendable, CaseIterable, Comparable {
    case nominal = 0
    case fair = 1
    case serious = 2
    case critical = 3

    public init(_ state: ProcessInfo.ThermalState) {
        switch state {
        case .nominal: self = .nominal
        case .fair: self = .fair
        case .serious: self = .serious
        case .critical: self = .critical
        @unknown default: self = .critical
        }
    }

    public var localizedName: String { L10n.string("thermal.\(Self.keys[rawValue])") }
    public var localizedDescription: String { L10n.string("thermal.\(Self.keys[rawValue]).description") }
    private static let keys = ["nominal", "fair", "serious", "critical"]
    public static func < (l: ThermalPressure, r: ThermalPressure) -> Bool { l.rawValue < r.rawValue }
}

public enum ProviderHealth: String, Codable, Sendable {
    case active
    case unavailable
    case failing

    public var localizedName: String { L10n.string("provider.\(rawValue)") }
}

/// Estado de um fornecedor de dados (para diagnóstico).
public struct ProviderStatus: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var health: ProviderHealth
    public var detail: String
    public var sensorCount: Int
    public init(id: String, name: String, health: ProviderHealth, detail: String, sensorCount: Int) {
        self.id = id
        self.name = name
        self.health = health
        self.detail = detail
        self.sensorCount = sensorCount
    }
}

/// Sensor encontrado mas descartado durante a descoberta (ex.: valor fisicamente impossível).
public struct RejectedSensor: Codable, Sendable, Hashable, Identifiable {
    public var id: String { "\(source.rawValue).\(technicalKey)" }
    public var source: SensorSource
    public var technicalKey: String
    public var reason: String
    public var rawValue: String?
    public init(source: SensorSource, technicalKey: String, reason: String, rawValue: String?) {
        self.source = source
        self.technicalKey = technicalKey
        self.reason = reason
        self.rawValue = rawValue
    }
}

/// Inventário de sensores, gerado na descoberta (e após recuperação de falhas).
public struct SensorInventory: Sendable, Equatable {
    public var generation: Int
    public var sensors: [SensorDescriptor]
    public var fans: [FanDescriptor]
    public var fanAvailability: FanAvailability
    public var providers: [ProviderStatus]
    public var rejected: [RejectedSensor]

    public init(generation: Int = 0, sensors: [SensorDescriptor] = [], fans: [FanDescriptor] = [],
                fanAvailability: FanAvailability = .unknown, providers: [ProviderStatus] = [],
                rejected: [RejectedSensor] = []) {
        self.generation = generation
        self.sensors = sensors
        self.fans = fans
        self.fanAvailability = fanAvailability
        self.providers = providers
        self.rejected = rejected
    }

    public func descriptor(_ id: SensorID) -> SensorDescriptor? { sensors.first { $0.id == id } }

    public var temperatureSensors: [SensorDescriptor] { sensors.filter { $0.kind == .temperature } }
}

/// Fotografia de uma recolha de dados.
public struct MonitorSnapshot: Sendable, Equatable {
    public var timestamp: Date
    public var readings: [SensorID: SensorReading]
    public var fans: [FanReading]
    public var thermalPressure: ThermalPressure
    /// Sensores marcados como duplicados (id → id do original).
    public var duplicates: [SensorID: SensorID]
    /// Duração da recolha (diagnóstico de desempenho).
    public var sampleDuration: TimeInterval

    public init(timestamp: Date, readings: [SensorID: SensorReading] = [:], fans: [FanReading] = [],
                thermalPressure: ThermalPressure = .nominal, duplicates: [SensorID: SensorID] = [:],
                sampleDuration: TimeInterval = 0) {
        self.timestamp = timestamp
        self.readings = readings
        self.fans = fans
        self.thermalPressure = thermalPressure
        self.duplicates = duplicates
        self.sampleDuration = sampleDuration
    }

    public func value(_ id: SensorID) -> Double? { readings[id]?.usableValue }
    public static let empty = MonitorSnapshot(timestamp: .distantPast)
}
