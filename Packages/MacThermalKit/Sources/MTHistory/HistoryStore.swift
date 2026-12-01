import Foundation
import MTCore

/// Intervalos de visualização do histórico.
public enum HistoryRange: Int, CaseIterable, Codable, Sendable, Identifiable {
    case oneMinute = 60
    case fiveMinutes = 300
    case fifteenMinutes = 900
    case thirtyMinutes = 1800
    case oneHour = 3600
    case sixHours = 21600
    case twentyFourHours = 86400

    public var id: Int { rawValue }
    public var seconds: TimeInterval { TimeInterval(rawValue) }
    public var localizedName: String { L10n.string("range.\(rawValue)") }
}

/// Ponto de uma série. `value == nil` representa um período sem dados (quebra na linha).
public struct HistoryPoint: Sendable, Equatable {
    public var date: Date
    public var value: Double?
    public var min: Double?
    public var max: Double?
    public init(date: Date, value: Double?, min: Double? = nil, max: Double? = nil) {
        self.date = date
        self.value = value
        self.min = min ?? value
        self.max = max ?? value
    }
}

/// Estatísticas acumuladas desde o arranque ou desde a última reinicialização.
public struct SensorStatistics: Sendable, Equatable, Codable {
    public var minimum: Double
    public var maximum: Double
    public var sum: Double
    public var count: Int
    public var average: Double { count > 0 ? sum / Double(count) : .nan }

    public init(first v: Double) {
        minimum = v
        maximum = v
        sum = v
        count = 1
    }

    public mutating func add(_ v: Double) {
        minimum = Swift.min(minimum, v)
        maximum = Swift.max(maximum, v)
        sum += v
        count += 1
    }
}

/// Buffer circular de uma resolução temporal, com colunas por sensor (Float32, NaN = sem dados).
struct HistoryTier {
    struct Column {
        var avg: [Float]
        var min: [Float]
        var max: [Float]
        init(capacity: Int) {
            avg = Array(repeating: .nan, count: capacity)
            min = avg
            max = avg
        }
    }

    let resolution: TimeInterval
    let capacity: Int
    var times: [Double]
    var start = 0
    var count = 0
    var columns: [SensorID: Column] = [:]

    init(resolution: TimeInterval, capacity: Int) {
        self.resolution = resolution
        self.capacity = capacity
        times = Array(repeating: .nan, count: capacity)
    }

    /// Índice físico do próximo elemento a escrever (sobrescreve o mais antigo quando cheio).
    mutating func nextSlot(time: Double) -> Int {
        let slot: Int
        if count < capacity {
            slot = (start + count) % capacity
            count += 1
        } else {
            slot = start
            start = (start + 1) % capacity
        }
        times[slot] = time
        return slot
    }

    mutating func push(time: Double, values: [SensorID: (avg: Double, min: Double, max: Double)]) {
        let slot = nextSlot(time: time)
        for id in values.keys where columns[id] == nil { columns[id] = Column(capacity: capacity) }
        for id in columns.keys {
            if let v = values[id] {
                columns[id]!.avg[slot] = Float(v.avg)
                columns[id]!.min[slot] = Float(v.min)
                columns[id]!.max[slot] = Float(v.max)
            } else {
                columns[id]!.avg[slot] = .nan
                columns[id]!.min[slot] = .nan
                columns[id]!.max[slot] = .nan
            }
        }
    }

    func physical(_ logical: Int) -> Int { (start + logical) % capacity }

    var oldestTime: Double? { count > 0 ? times[physical(0)] : nil }

    /// Pontos lógicos com tempo >= `since`.
    func points(_ id: SensorID, since: Double) -> [HistoryPoint] {
        guard count > 0 else { return [] }
        let col = columns[id]
        // Pesquisa binária do primeiro índice >= since (os tempos são crescentes).
        var lo = 0, hi = count
        while lo < hi {
            let mid = (lo + hi) / 2
            if times[physical(mid)] < since { lo = mid + 1 } else { hi = mid }
        }
        var out: [HistoryPoint] = []
        out.reserveCapacity(count - lo)
        for i in lo..<count {
            let p = physical(i)
            let date = Date(timeIntervalSince1970: times[p])
            if let col, !col.avg[p].isNaN {
                out.append(HistoryPoint(date: date, value: Double(col.avg[p]),
                                        min: Double(col.min[p]), max: Double(col.max[p])))
            } else {
                out.append(HistoryPoint(date: date, value: nil))
            }
        }
        return out
    }

    mutating func clear() {
        times = Array(repeating: .nan, count: capacity)
        start = 0
        count = 0
        columns.removeAll()
    }

    var estimatedBytes: Int { capacity * 8 + columns.count * capacity * 4 * 3 }
}

/// Acumulador de um intervalo temporal (para as resoluções agregadas).
struct BucketAccumulator {
    var bucketStart: Double?
    var values: [SensorID: (sum: Double, count: Int, min: Double, max: Double)] = [:]

    mutating func add(_ id: SensorID, _ v: Double) {
        if var e = values[id] {
            e.sum += v
            e.count += 1
            e.min = Swift.min(e.min, v)
            e.max = Swift.max(e.max, v)
            values[id] = e
        } else {
            values[id] = (v, 1, v, v)
        }
    }

    func flushed() -> [SensorID: (avg: Double, min: Double, max: Double)] {
        values.mapValues { ($0.sum / Double($0.count), $0.min, $0.max) }
    }
}

/// Histórico de monitorização em memória, com dimensão limitada:
/// - resolução nativa: últimas 3600 recolhas (1 h a 1 s; 2 h a 2 s);
/// - resolução de 10 s: 6 horas;
/// - resolução de 60 s: 24 horas.
///
/// Thread-safe (bloqueio interno): escrita pelo recolhedor, leitura pela interface.
public final class HistoryStore: @unchecked Sendable {
    public static let rawCapacity = 3600
    public static let mediumResolution: TimeInterval = 10
    public static let mediumCapacity = 2160
    public static let longResolution: TimeInterval = 60
    public static let longCapacity = 1440

    private let lock = NSLock()
    private var raw = HistoryTier(resolution: 0, capacity: HistoryStore.rawCapacity)
    private var medium = HistoryTier(resolution: HistoryStore.mediumResolution, capacity: HistoryStore.mediumCapacity)
    private var long = HistoryTier(resolution: HistoryStore.longResolution, capacity: HistoryStore.longCapacity)
    private var mediumAcc = BucketAccumulator()
    private var longAcc = BucketAccumulator()
    private var stats: [SensorID: SensorStatistics] = [:]
    private var lastTime: Double?
    public private(set) var statisticsSince = Date()

    public init() {}

    // MARK: Escrita

    public func append(_ snapshot: MonitorSnapshot) {
        let t = snapshot.timestamp.timeIntervalSince1970
        var values: [SensorID: Double] = [:]
        for (id, r) in snapshot.readings where r.status == .ok {
            if let v = r.value, v.isFinite { values[id] = v }
        }
        lock.lock()
        defer { lock.unlock() }
        // Ignora recolhas fora de ordem (ex.: relógio ajustado para trás).
        if let last = lastTime, t <= last { return }
        lastTime = t
        raw.push(time: t, values: values.mapValues { ($0, $0, $0) })
        accumulate(&mediumAcc, into: &medium, time: t, values: values)
        accumulate(&longAcc, into: &long, time: t, values: values)
        for (id, v) in values {
            if stats[id] == nil { stats[id] = SensorStatistics(first: v) } else { stats[id]!.add(v) }
        }
    }

    private func accumulate(_ acc: inout BucketAccumulator, into tier: inout HistoryTier,
                            time t: Double, values: [SensorID: Double]) {
        let res = tier.resolution
        let bucket = (t / res).rounded(.down) * res
        if let start = acc.bucketStart, bucket > start {
            tier.push(time: start, values: acc.flushed())
            acc = BucketAccumulator()
        }
        if acc.bucketStart == nil { acc.bucketStart = bucket }
        for (id, v) in values { acc.add(id, v) }
    }

    // MARK: Leitura

    /// Série de um sensor no intervalo pedido, com quebras nos períodos sem dados e reduzida a
    /// `maxPoints` pontos (média por intervalo; mínimos/máximos preservados).
    public func series(_ id: SensorID, range: TimeInterval, now: Date = Date(), maxPoints: Int = 600) -> [HistoryPoint] {
        let since = now.timeIntervalSince1970 - range
        lock.lock()
        let tier: HistoryTier
        if let oldest = raw.oldestTime, oldest <= since || range <= 3600 && raw.count < HistoryStore.rawCapacity {
            tier = raw
        } else if range <= 6 * 3600 {
            tier = medium
        } else {
            tier = long
        }
        var points = tier.points(id, since: since)
        // O nível nativo ainda não cobre o período (ex.: após reiniciar com histórico restaurado):
        // acrescenta antes os pontos agregados de 10 s/60 s anteriores ao primeiro ponto nativo.
        if tier.resolution == 0, let rawOldest = raw.oldestTime, rawOldest > since {
            let older = (medium.count > 0 ? medium : long).points(id, since: since)
                .filter { $0.date.timeIntervalSince1970 < rawOldest }
            points = older + points
        }
        // Inclui o intervalo agregado em curso (para as resoluções de 10 s / 60 s).
        if tier.resolution > 0 {
            let acc = tier.resolution == HistoryStore.mediumResolution ? mediumAcc : longAcc
            if let start = acc.bucketStart, let v = acc.flushed()[id], start >= since {
                points.append(HistoryPoint(date: Date(timeIntervalSince1970: start), value: v.avg, min: v.min, max: v.max))
            }
        }
        lock.unlock()
        let continuous = HistorySeriesProcessing.bridgeShortGaps(HistorySeriesProcessing.insertGaps(points),
                                                                 maxDuration: HistorySeriesProcessing.bridgeableGap)
        return HistorySeriesProcessing.downsample(continuous, maxPoints: maxPoints)
    }

    public func statistics(_ id: SensorID) -> SensorStatistics? {
        lock.lock()
        defer { lock.unlock() }
        return stats[id]
    }

    public func resetStatistics() {
        lock.lock()
        stats.removeAll()
        statisticsSince = Date()
        lock.unlock()
    }

    public func clear() {
        lock.lock()
        raw.clear()
        medium.clear()
        long.clear()
        mediumAcc = BucketAccumulator()
        longAcc = BucketAccumulator()
        stats.removeAll()
        lastTime = nil
        statisticsSince = Date()
        lock.unlock()
    }

    /// Estimativa da memória ocupada pelos buffers (bytes).
    public var estimatedMemoryBytes: Int {
        lock.lock()
        defer { lock.unlock() }
        return raw.estimatedBytes + medium.estimatedBytes + long.estimatedBytes
    }

    public var sampleCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return raw.count
    }

    // MARK: Persistência

    /// Estado serializável (resoluções de 10 s e 60 s).
    public func persistedState() -> PersistedHistory {
        lock.lock()
        defer { lock.unlock() }
        return PersistedHistory(version: PersistedHistory.currentVersion, savedAt: Date(),
                                medium: PersistedTier(medium), long: PersistedTier(long))
    }

    /// Restaura um estado guardado, descartando dados mais antigos do que `maxAge`.
    public func restore(_ state: PersistedHistory, maxAge: TimeInterval = 86400, now: Date = Date()) {
        guard state.version == PersistedHistory.currentVersion else { return }
        let cutoff = now.timeIntervalSince1970 - maxAge
        lock.lock()
        defer { lock.unlock() }
        state.medium.restore(into: &medium, cutoff: cutoff)
        state.long.restore(into: &long, cutoff: cutoff)
    }
}

// MARK: - Processamento de séries

public enum HistorySeriesProcessing {
    /// Interrupções até esta duração (ex.: GPU em repouso, núcleos desligados) não cortam a linha
    /// dos gráficos. Interrupções mais longas continuam a aparecer como lacunas.
    public static let bridgeableGap: TimeInterval = 60

    /// Remove sequências de pontos sem valor quando os pontos válidos à volta estão a ≤ `maxDuration`.
    /// Os dados guardados não são alterados: isto afeta apenas a apresentação.
    public static func bridgeShortGaps(_ points: [HistoryPoint], maxDuration: TimeInterval) -> [HistoryPoint] {
        guard points.contains(where: { $0.value == nil }) else { return points }
        var out: [HistoryPoint] = []
        out.reserveCapacity(points.count)
        var i = 0
        while i < points.count {
            guard points[i].value == nil else {
                out.append(points[i])
                i += 1
                continue
            }
            var j = i
            while j < points.count && points[j].value == nil { j += 1 }
            let before = out.last(where: { $0.value != nil })
            let after = j < points.count ? points[j] : nil
            let bridge: Bool
            if let b = before, let a = after {
                bridge = a.date.timeIntervalSince(b.date) <= maxDuration
            } else {
                bridge = false
            }
            if !bridge { out.append(contentsOf: points[i..<j]) }
            i = j
        }
        return out
    }

    /// Insere pontos nulos quando o intervalo entre pontos excede 2,5× o espaçamento típico
    /// (ex.: repouso do Mac, aplicação encerrada).
    public static func insertGaps(_ points: [HistoryPoint]) -> [HistoryPoint] {
        guard points.count >= 3 else { return points }
        var deltas: [Double] = []
        deltas.reserveCapacity(points.count)
        for i in 1..<points.count { deltas.append(points[i].date.timeIntervalSince(points[i - 1].date)) }
        let sorted = deltas.sorted()
        let median = sorted[sorted.count / 2]
        let threshold = max(median * 2.5, 1)
        var out: [HistoryPoint] = [points[0]]
        out.reserveCapacity(points.count + 8)
        for i in 1..<points.count {
            if deltas[i - 1] > threshold {
                out.append(HistoryPoint(date: points[i - 1].date.addingTimeInterval(median), value: nil))
            }
            out.append(points[i])
        }
        return out
    }

    /// Reduz o número de pontos agregando por intervalos de tempo iguais.
    public static func downsample(_ points: [HistoryPoint], maxPoints: Int) -> [HistoryPoint] {
        guard maxPoints > 0, points.count > maxPoints, let first = points.first, let last = points.last else { return points }
        let span = last.date.timeIntervalSince(first.date)
        guard span > 0 else { return points }
        let step = span / Double(maxPoints)
        var out: [HistoryPoint] = []
        out.reserveCapacity(maxPoints + 1)
        var bucketIndex = 0
        var sum = 0.0, n = 0, lo = Double.infinity, hi = -Double.infinity
        var sawGap = false
        func flush() {
            let date = first.date.addingTimeInterval(Double(bucketIndex) * step)
            if n > 0 {
                out.append(HistoryPoint(date: date, value: sum / Double(n), min: lo, max: hi))
            } else if sawGap {
                out.append(HistoryPoint(date: date, value: nil))
            }
            sum = 0; n = 0; lo = .infinity; hi = -.infinity; sawGap = false
        }
        for p in points {
            let b = min(Int(p.date.timeIntervalSince(first.date) / step), maxPoints - 1)
            if b != bucketIndex {
                flush()
                bucketIndex = b
            }
            if let v = p.value {
                sum += v
                n += 1
                lo = min(lo, p.min ?? v)
                hi = max(hi, p.max ?? v)
            } else {
                sawGap = true
            }
        }
        flush()
        return out
    }

    /// Estatísticas (mínimo, máximo, média) de uma série.
    public static func summary(_ points: [HistoryPoint]) -> (min: Double, max: Double, avg: Double)? {
        let vals = points.compactMap(\.value)
        guard !vals.isEmpty else { return nil }
        let lo = points.compactMap(\.min).min() ?? vals.min()!
        let hi = points.compactMap(\.max).max() ?? vals.max()!
        return (lo, hi, vals.reduce(0, +) / Double(vals.count))
    }
}
