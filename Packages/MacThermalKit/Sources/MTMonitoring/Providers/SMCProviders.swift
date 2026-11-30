import Foundation
import MTCore
import MTHardware

/// Temperaturas lidas do AppleSMC (Intel e Apple Silicon).
public final class SMCTemperatureProvider: TemperatureProvider {
    public let providerID = "smc"
    private let smc: SMCReading
    private var keys: [(id: SensorID, key: String)] = []

    public init(smc: SMCReading) { self.smc = smc }

    public func discover(profile: HardwareProfile, options: MonitoringOptions) -> DiscoveryResult {
        keys.removeAll()
        var sensors: [SensorDescriptor] = []
        var rejected: [RejectedSensor] = []
        do {
            try smc.open()
        } catch {
            return DiscoveryResult(sensors: [], rejected: [], status: ProviderStatus(
                id: providerID, name: L10n.string("provider.name.smc"), health: .unavailable,
                detail: "\(error)", sensorCount: 0))
        }

        let catalog = SensorCatalog.smcEntries(for: profile)
        var total = 0
        var ignoredUnknown = 0
        let count = (try? smc.keyCount()) ?? 0
        for index in 0..<count {
            guard let key = try? smc.key(at: index), key.hasPrefix("T") else { continue }
            guard let info = try? smc.keyInfo(key), SMCValueDecoder.isNumeric(info.type) else { continue }
            total += 1
            let raw = try? smc.read(key)
            let value = raw?.numeric

            if let entry = catalog[key] {
                guard let v = value else {
                    rejected.append(RejectedSensor(source: .smc, technicalKey: key,
                                                   reason: L10n.string("reject.readFailed"), rawValue: nil))
                    continue
                }
                if v != 0 && !ReadingValidator.temperatureRange.contains(v) {
                    rejected.append(RejectedSensor(source: .smc, technicalKey: key,
                                                   reason: L10n.string("reject.outOfRange"),
                                                   rawValue: String(format: "%.2f", v)))
                    continue
                }
                let id = SensorID.smc(key)
                sensors.append(SensorDescriptor(
                    id: id, source: .smc, category: entry.category, name: entry.localizedName,
                    technicalKey: key, dataType: info.type,
                    confidence: SensorCatalog.confidence(for: key, profile: profile),
                    includeInAggregates: entry.aggregate, sortIndex: entry.index ?? 0,
                    note: entry.note.map(L10n.string), inactiveSentinel: entry.inactiveSentinel))
                keys.append((id, key))
            } else if options.includeUnidentified {
                guard let v = value, ReadingValidator.isPlausibleTemperature(v), v >= -20, v <= 130 else {
                    rejected.append(RejectedSensor(source: .smc, technicalKey: key,
                                                   reason: L10n.string("reject.unidentifiedImplausible"),
                                                   rawValue: value.map { String(format: "%.2f", $0) }))
                    continue
                }
                let inferred = SensorCatalog.inferredCategory(forUnknownKey: key, architecture: profile.architecture)
                let id = SensorID.smc(key)
                sensors.append(SensorDescriptor(
                    id: id, source: .smc, category: inferred ?? .unidentified,
                    name: L10n.format("sensor.smc.unidentified", key), technicalKey: key, dataType: info.type,
                    confidence: inferred == nil ? .unidentified : .inferred, includeInAggregates: false))
                keys.append((id, key))
            } else {
                ignoredUnknown += 1
            }
        }
        let detail = L10n.format("provider.smc.detail", count, total, sensors.count, ignoredUnknown)
        return DiscoveryResult(sensors: sensors, rejected: rejected, status: ProviderStatus(
            id: providerID, name: L10n.string("provider.name.smc"), health: sensors.isEmpty ? .unavailable : .active,
            detail: detail, sensorCount: sensors.count))
    }

    public func read() -> ProviderReadResult {
        var r = ProviderReadResult()
        guard smc.isOpen else {
            r.connectionLost = !keys.isEmpty
            r.failed = Set(keys.map(\.id))
            return r
        }
        var connectionErrors = 0
        for (id, key) in keys {
            do {
                let raw = try smc.read(key)
                if let v = raw.numeric { r.values[id] = v } else { r.failed.insert(id) }
            } catch let e as SMCError {
                r.failed.insert(id)
                if e.isConnectionFailure { connectionErrors += 1 }
            } catch {
                r.failed.insert(id)
            }
        }
        // Se todas as leituras falharam por erro de ligação, assinala perda da ligação.
        if !keys.isEmpty && connectionErrors == keys.count { r.connectionLost = true }
        return r
    }

    public func recover() -> Bool {
        smc.close()
        do { try smc.open(); return true } catch { return false }
    }
}

/// Ventoinhas lidas do AppleSMC. Apenas leitura: as chaves de controlo (F%dMd, F%dTg, Ftst, FS!)
/// nunca são escritas.
public final class SMCFanProvider: FanProvider {
    private let smc: SMCReading
    private var fanCount = 0
    private var modeKeyFormat = "F%dMd"

    public init(smc: SMCReading) { self.smc = smc }

    public func discoverFans() -> (fans: [FanDescriptor], availability: FanAvailability, status: ProviderStatus) {
        let name = L10n.string("provider.name.fans")
        do { try smc.open() } catch {
            fanCount = 0
            return ([], .unknown, ProviderStatus(id: "fans", name: name, health: .unavailable, detail: "\(error)", sensorCount: 0))
        }
        guard let n = (try? smc.read("FNum"))?.numeric else {
            // Sem chave FNum: tratamos como "não determinável" e não como "sem ventoinhas".
            fanCount = 0
            return ([], .unknown, ProviderStatus(id: "fans", name: name, health: .unavailable,
                                                 detail: L10n.string("provider.fans.noFNum"), sensorCount: 0))
        }
        fanCount = max(0, min(Int(n), 8))
        if (try? smc.keyInfo("F0md")) != nil { modeKeyFormat = "F%dmd" }
        var fans: [FanDescriptor] = []
        for i in 0..<fanCount {
            let technical = fanIdentifier(i)
            fans.append(FanDescriptor(index: i, name: L10n.format("fan.name.n", i + 1), technicalName: technical))
        }
        let availability: FanAvailability = fanCount == 0 ? .noFans : .present
        return (fans, availability, ProviderStatus(id: "fans", name: name, health: .active,
                                                   detail: L10n.format("provider.fans.detail", fanCount), sensorCount: fanCount))
    }

    /// Nome técnico (F%dID), quando existe; os bytes 4…15 contêm texto ASCII.
    private func fanIdentifier(_ i: Int) -> String? {
        guard let raw = try? smc.read("F\(i)ID"), raw.bytes.count > 4 else { return nil }
        let text = String(decoding: raw.bytes.dropFirst(4).filter { (0x20...0x7e).contains($0) }, as: UTF8.self)
            .trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : text
    }

    public func readFans() -> [FanReading] {
        (0..<fanCount).map { i in
            func num(_ suffix: String) -> Double? { (try? smc.read("F\(i)\(suffix)"))?.numeric }
            let actualResult = Result { try smc.read("F\(i)Ac") }
            let modeKey = String(format: modeKeyFormat, i)
            let mode = (try? smc.read(modeKey))?.numeric.map { Int($0) }
            switch actualResult {
            case .success(let raw):
                guard let a = raw.numeric, ReadingValidator.isPlausibleRPM(a) else {
                    return FanReading(index: i, actual: nil, minimum: num("Mn"), maximum: num("Mx"),
                                      target: num("Tg"), mode: mode, status: .unavailable)
                }
                return FanReading(index: i, actual: a, minimum: num("Mn"), maximum: num("Mx"),
                                  target: num("Tg"), mode: mode, status: a < 1 ? .stopped : .running)
            case .failure:
                return FanReading(index: i, actual: nil, minimum: nil, maximum: nil, target: nil, mode: nil,
                                  status: .communicationError)
            }
        }
    }
}
