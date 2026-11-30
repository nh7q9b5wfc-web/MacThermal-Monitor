import Foundation
import MTCore

/// Opções que afetam a descoberta de sensores.
public struct MonitoringOptions: Sendable, Equatable {
    /// Incluir chaves SMC/HID não catalogadas (identificadas apenas pelo código técnico).
    public var includeUnidentified: Bool
    public init(includeUnidentified: Bool = false) { self.includeUnidentified = includeUnidentified }
}

public struct DiscoveryResult {
    public var sensors: [SensorDescriptor]
    public var rejected: [RejectedSensor]
    public var status: ProviderStatus
}

public struct ProviderReadResult {
    /// Valores lidos com sucesso (°C ou RPM).
    public var values: [SensorID: Double] = [:]
    /// Sensores cuja leitura falhou neste ciclo.
    public var failed: Set<SensorID> = []
    /// A ligação à fonte foi perdida (justifica recuperação).
    public var connectionLost = false
}

/// Fornecedor de temperaturas. Implementações não são thread-safe: o motor chama-as sempre
/// a partir do mesmo contexto de execução (o recolhedor).
public protocol TemperatureProvider: AnyObject {
    var providerID: String { get }
    func discover(profile: HardwareProfile, options: MonitoringOptions) -> DiscoveryResult
    func read() -> ProviderReadResult
    /// Tenta restabelecer a ligação após falha. Devolve true se recuperou.
    func recover() -> Bool
    /// Intervalo mínimo entre leituras reais (fontes com custo elevado). 0 = em cada ciclo.
    var minimumReadInterval: TimeInterval { get }
}

public extension TemperatureProvider {
    var minimumReadInterval: TimeInterval { 0 }
}

/// Fornecedor de ventoinhas.
public protocol FanProvider: AnyObject {
    func discoverFans() -> (fans: [FanDescriptor], availability: FanAvailability, status: ProviderStatus)
    func readFans() -> [FanReading]
}

/// Validação física dos valores lidos.
public enum ReadingValidator {
    /// Intervalo fisicamente plausível para uma temperatura interna (°C).
    public static let temperatureRange: ClosedRange<Double> = -40...150
    /// Intervalo plausível de rotação (RPM).
    public static let fanRange: ClosedRange<Double> = 0...20_000

    public static func status(forTemperature v: Double) -> ReadingStatus {
        guard v.isFinite else { return .invalid }
        // Em Apple Silicon, 0 exato significa sensor inativo (ex.: núcleo desligado).
        if v == 0 { return .unavailable }
        return temperatureRange.contains(v) ? .ok : .invalid
    }

    public static func isPlausibleTemperature(_ v: Double) -> Bool {
        v.isFinite && v != 0 && temperatureRange.contains(v)
    }

    public static func isPlausibleRPM(_ v: Double) -> Bool {
        v.isFinite && fanRange.contains(v)
    }
}
