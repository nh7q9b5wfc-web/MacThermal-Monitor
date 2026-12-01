import Foundation
import os
import MTCore
import MTHardware

/// Registo de diagnóstico (unified logging): `log stream --predicate 'subsystem == "pt.macthermalmonitor"'`.
let engineLog = Logger(subsystem: "pt.macthermalmonitor", category: "engine")

/// Motor único de recolha: descobre sensores, lê todos os fornecedores, valida, calcula
/// agregados, deteta duplicados e dados desatualizados, e recupera de falhas de comunicação.
///
/// Não é thread-safe: é usado exclusivamente pelo `SensorSampler` (actor).
public final class MonitoringEngine {
    public let profile: HardwareProfile
    private let providers: [TemperatureProvider]
    private let fanProvider: FanProvider?
    private let thermalState: () -> ThermalPressure

    public private(set) var inventory = SensorInventory()
    public private(set) var options = MonitoringOptions()

    /// Janela máxima em que um valor antigo é apresentado como "desatualizado".
    public var staleWindow: TimeInterval = 10

    private var lastGood: [SensorID: (value: Double, time: Date)] = [:]
    private var duplicateDetector = DuplicateDetector()
    private var recovery: [String: (failures: Int, nextAttempt: Date)] = [:]
    private var aggregateGroups: [(category: SensorCategory, members: [SensorID])] = []
    private var descriptorIndex: [SensorID: SensorDescriptor] = [:]
    private var cachedResults: [String: (time: Date, result: ProviderReadResult)] = [:]
    /// Agregados atualmente sem leituras válidas (para registar só as transições).
    private var unavailableAggregates: Set<SensorCategory> = []
    /// Última leitura real de cada agregado (média/máximo).
    private var lastAggregate: [SensorID: (value: Double, time: Date)] = [:]

    /// Tempo durante o qual um agregado sem leituras válidas mantém a última leitura REAL, marcada
    /// como desatualizada. Motivo: no M4 Pro, a GPU desliga-se (power-gating) quando está parada e
    /// o SMC devolve então valores fixos impossíveis (0,0 / −4,0 / 2,4 °C) em todas as chaves da
    /// GPU, durante segundos de cada vez (observado a 01/12/2026). Sem esta janela, a média
    /// alternava entre um valor e «—» de poucos em poucos segundos.
    public var aggregateHoldWindow: TimeInterval = 60

    public init(profile: HardwareProfile, providers: [TemperatureProvider], fanProvider: FanProvider?,
                thermalState: @escaping () -> ThermalPressure = { ThermalPressure(ProcessInfo.processInfo.thermalState) }) {
        self.profile = profile
        self.providers = providers
        self.fanProvider = fanProvider
        self.thermalState = thermalState
    }

    /// Motor ligado ao hardware real.
    public static func live(profile: HardwareProfile) -> MonitoringEngine {
        let smc = SMCConnection()
        var providers: [TemperatureProvider] = [SMCTemperatureProvider(smc: smc)]
        if profile.architecture == .appleSilicon { providers.append(HIDTemperatureProvider(hid: HIDTemperatureSensors())) }
        providers.append(BatteryTemperatureProvider())
        return MonitoringEngine(profile: profile, providers: providers, fanProvider: SMCFanProvider(smc: smc))
    }

    // MARK: Descoberta

    @discardableResult
    public func discover(options: MonitoringOptions) -> SensorInventory {
        self.options = options
        var sensors: [SensorDescriptor] = []
        var rejected: [RejectedSensor] = []
        var statuses: [ProviderStatus] = []
        for p in providers {
            let r = p.discover(profile: profile, options: options)
            // Evita IDs repetidos entre fornecedores.
            let existing = Set(sensors.map(\.id))
            sensors += r.sensors.filter { !existing.contains($0.id) }
            rejected += r.rejected
            statuses.append(r.status)
        }

        var fans: [FanDescriptor] = []
        var availability = FanAvailability.unknown
        if let fp = fanProvider {
            let f = fp.discoverFans()
            fans = f.fans
            availability = f.availability
            statuses.append(f.status)
            for fan in fans {
                sensors.append(SensorDescriptor(id: fan.id, kind: .fanSpeed, source: .smc, category: .fan,
                                                name: fan.name, technicalKey: "F\(fan.index)Ac",
                                                confidence: .catalog, sortIndex: fan.index))
            }
        }

        sensors += buildDerived(from: sensors)
        sensors.sort { ($0.category, $0.aggregation == .measured ? 1 : 0, $0.sortIndex, $0.name) <
                       ($1.category, $1.aggregation == .measured ? 1 : 0, $1.sortIndex, $1.name) }

        cachedResults.removeAll()
        descriptorIndex = Dictionary(sensors.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        inventory = SensorInventory(generation: inventory.generation + 1, sensors: sensors, fans: fans,
                                    fanAvailability: availability, providers: statuses, rejected: rejected)
        duplicateDetector = DuplicateDetector()
        lastGood = lastGood.filter { k, _ in sensors.contains { $0.id == k } }
        return inventory
    }

    /// Categorias com agregados (média e máximo) e respetivos membros.
    private func buildDerived(from sensors: [SensorDescriptor]) -> [SensorDescriptor] {
        aggregateGroups.removeAll()
        let measured = sensors.filter { $0.kind == .temperature && $0.includeInAggregates }
        let groups: [SensorCategory: [SensorCategory]] = [
            .cpu: [.cpu, .cpuPerformance, .cpuEfficiency],
            .cpuPerformance: [.cpuPerformance], .cpuEfficiency: [.cpuEfficiency],
            .gpu: [.gpu], .soc: [.soc], .neuralEngine: [.neuralEngine], .memory: [.memory],
            .storage: [.storage], .battery: [.battery],
        ]
        var out: [SensorDescriptor] = []
        for category in SensorCategory.allCases {
            guard let members = groups[category] else { continue }
            let ids = measured.filter { members.contains($0.category) }.map(\.id)
            guard ids.count >= 2 else { continue }
            // P/E apenas quando existem ambos (senão coincidiriam com o agregado da CPU).
            if (category == .cpuPerformance || category == .cpuEfficiency),
               !(measured.contains { $0.category == .cpuPerformance } && measured.contains { $0.category == .cpuEfficiency }) {
                continue
            }
            aggregateGroups.append((category, ids))
            for agg in [Aggregation.average, .maximum] {
                out.append(SensorDescriptor(
                    id: .derived(category, agg), source: .derived, category: category,
                    name: L10n.format(agg == .average ? "derived.avg" : "derived.max", category.localizedName),
                    technicalKey: L10n.format("derived.technical", ids.count),
                    confidence: .catalog, aggregation: agg, includeInAggregates: false,
                    sortIndex: agg == .average ? -2 : -1))
            }
        }
        return out
    }

    // MARK: Recolha

    public func sample(now: Date = Date()) -> (snapshot: MonitorSnapshot, inventoryChanged: Bool) {
        let start = DispatchTime.now().uptimeNanoseconds
        var readings: [SensorID: SensorReading] = [:]
        var inventoryChanged = false

        for p in providers {
            if let rec = recovery[p.providerID] {
                // Fornecedor em falha: tenta recuperar com espera exponencial.
                if now >= rec.nextAttempt {
                    if p.recover() {
                        engineLog.notice("Fornecedor \(p.providerID, privacy: .public) recuperado após \(rec.failures) tentativa(s); nova descoberta")
                        recovery[p.providerID] = nil
                        discover(options: options)
                        inventoryChanged = true
                    } else {
                        let failures = rec.failures + 1
                        engineLog.error("Fornecedor \(p.providerID, privacy: .public): recuperação falhou (tentativa \(failures))")
                        let delay = min(pow(2, Double(failures)), 60)
                        recovery[p.providerID] = (failures, now.addingTimeInterval(delay))
                    }
                }
            }
            // Fontes dispendiosas: reutiliza a última leitura enquanto estiver dentro do intervalo mínimo.
            let r: ProviderReadResult
            let readTime: Date
            if p.minimumReadInterval > 0, let cached = cachedResults[p.providerID],
               now.timeIntervalSince(cached.time) < p.minimumReadInterval, now >= cached.time, !inventoryChanged {
                r = cached.result
                readTime = cached.time
            } else {
                r = p.read()
                readTime = now
                if p.minimumReadInterval > 0 { cachedResults[p.providerID] = (now, r) }
            }
            if r.connectionLost && recovery[p.providerID] == nil {
                engineLog.error("Fornecedor \(p.providerID, privacy: .public): ligação perdida (\(r.failed.count) leituras falhadas)")
                recovery[p.providerID] = (1, now.addingTimeInterval(2))
            } else if !r.failed.isEmpty && readTime == now {
                let keys = r.failed.map(\.rawValue).sorted().prefix(12).joined(separator: ",")
                engineLog.notice("Fornecedor \(p.providerID, privacy: .public): \(r.failed.count) leitura(s) falhada(s): \(keys, privacy: .public)")
            }
            for (id, v) in r.values { readings[id] = classify(id: id, value: v, now: readTime) }
            for id in r.failed { readings[id] = staleOrError(id: id, now: now) }
        }

        let fans = fanProvider?.readFans() ?? []
        for f in fans {
            if let a = f.actual {
                readings[.fan(f.index)] = .ok(a, at: now)
                lastGood[.fan(f.index)] = (a, now)
            } else if f.status == .communicationError {
                readings[.fan(f.index)] = staleOrError(id: .fan(f.index), now: now)
            } else {
                readings[.fan(f.index)] = .missing(.unavailable, at: now)
            }
        }

        // Duplicados (valores idênticos de forma persistente dentro da mesma categoria).
        duplicateDetector.observe(readings: readings, groups: aggregateGroups.filter {
            ![.cpu].contains($0.category) // a CPU é a união de P/E; os pares são avaliados nos subgrupos
        }.map(\.members) + [inventory.sensors.filter { $0.category == .cpu && $0.includeInAggregates }.map(\.id)])

        // Agregados.
        for group in aggregateGroups {
            let values = group.members
                .filter { duplicateDetector.duplicates[$0] == nil }
                .compactMap { readings[$0]?.status == .ok ? readings[$0]?.value : nil }
            let avgID = SensorID.derived(group.category, .average)
            let maxID = SensorID.derived(group.category, .maximum)
            if values.isEmpty {
                for id in [avgID, maxID] {
                    if let last = lastAggregate[id], now.timeIntervalSince(last.time) <= aggregateHoldWindow {
                        readings[id] = SensorReading(value: last.value, status: .stale, timestamp: last.time)
                    } else {
                        readings[id] = .missing(.unavailable, at: now)
                    }
                }
                if unavailableAggregates.insert(group.category).inserted {
                    let detail = group.members.map { id -> String in
                        let r = readings[id]
                        let v = r?.value.map { String(format: "%.2f", $0) } ?? "-"
                        let dup = duplicateDetector.duplicates[id] != nil ? "(dup)" : ""
                        return "\(id.rawValue)=\(v)/\(r?.status.rawValue ?? "sem-leitura")\(dup)"
                    }.joined(separator: " ")
                    engineLog.info("Agregado \(group.category.rawValue, privacy: .public) sem leituras válidas: \(detail, privacy: .public)")
                }
            } else {
                if unavailableAggregates.remove(group.category) != nil {
                    engineLog.info("Agregado \(group.category.rawValue, privacy: .public) de novo com leituras válidas")
                }
                let avg = values.reduce(0, +) / Double(values.count)
                let mx = values.max()!
                readings[avgID] = .ok(avg, at: now)
                readings[maxID] = .ok(mx, at: now)
                lastAggregate[avgID] = (avg, now)
                lastAggregate[maxID] = (mx, now)
            }
        }

        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
        let snap = MonitorSnapshot(timestamp: now, readings: readings, fans: fans,
                                   thermalPressure: thermalState(), duplicates: duplicateDetector.duplicates,
                                   sampleDuration: elapsed)
        return (snap, inventoryChanged)
    }

    private func classify(id: SensorID, value: Double, now: Date) -> SensorReading {
        var status = ReadingValidator.status(forTemperature: value)
        if status == .ok, let d = descriptorIndex[id] {
            if let sentinel = d.inactiveSentinel, value == sentinel { status = .unavailable }
            if let floor = d.minimumPlausible, value < floor { status = .unavailable }
        }
        switch status {
        case .ok:
            lastGood[id] = (value, now)
            return .ok(value, at: now)
        case .unavailable:
            return .missing(.unavailable, at: now)
        default:
            return SensorReading(value: nil, status: .invalid, timestamp: now)
        }
    }

    private func staleOrError(id: SensorID, now: Date) -> SensorReading {
        if let lg = lastGood[id], now.timeIntervalSince(lg.time) <= staleWindow {
            return SensorReading(value: lg.value, status: .stale, timestamp: lg.time)
        }
        return .missing(.communicationError, at: now)
    }
}

/// Deteção de sensores duplicados: dois sensores da mesma categoria são considerados
/// duplicados se devolverem exatamente o mesmo valor em pelo menos `requiredMatches` leituras,
/// com pelo menos `requiredChanges` variações do valor (para excluir sensores parados).
/// Uma única divergência elimina definitivamente o par.
public struct DuplicateDetector {
    struct Pair: Hashable { let a: SensorID; let b: SensorID }
    struct Stat { var matches = 0; var changes = 0; var last: Double? }

    public var requiredMatches = 10
    public var requiredChanges = 2
    private var stats: [Pair: Stat] = [:]
    private var disproved: Set<Pair> = []
    /// duplicado → original
    public private(set) var duplicates: [SensorID: SensorID] = [:]

    public init() {}

    public mutating func observe(readings: [SensorID: SensorReading], groups: [[SensorID]]) {
        for members in groups where members.count >= 2 {
            for i in 0..<(members.count - 1) {
                for j in (i + 1)..<members.count {
                    let pair = Pair(a: members[i], b: members[j])
                    if disproved.contains(pair) || duplicates[pair.b] != nil { continue }
                    guard let ra = readings[pair.a], ra.status == .ok, let va = ra.value,
                          let rb = readings[pair.b], rb.status == .ok, let vb = rb.value else { continue }
                    if va != vb {
                        disproved.insert(pair)
                        stats[pair] = nil
                        continue
                    }
                    var s = stats[pair] ?? Stat()
                    s.matches += 1
                    if let last = s.last, last != va { s.changes += 1 }
                    s.last = va
                    stats[pair] = s
                    if s.matches >= requiredMatches && s.changes >= requiredChanges {
                        duplicates[pair.b] = duplicates[pair.a] ?? pair.a
                        stats[pair] = nil
                    }
                }
            }
        }
    }
}
