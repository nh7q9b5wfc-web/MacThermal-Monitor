import Foundation
import MTCore
import MTHardware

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
                        recovery[p.providerID] = nil
                        discover(options: options)
                        inventoryChanged = true
                    } else {
                        let failures = rec.failures + 1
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
                recovery[p.providerID] = (1, now.addingTimeInterval(2))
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
                readings[avgID] = .missing(.unavailable, at: now)
                readings[maxID] = .missing(.unavailable, at: now)
            } else {
                readings[avgID] = .ok(values.reduce(0, +) / Double(values.count), at: now)
                readings[maxID] = .ok(values.max()!, at: now)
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
