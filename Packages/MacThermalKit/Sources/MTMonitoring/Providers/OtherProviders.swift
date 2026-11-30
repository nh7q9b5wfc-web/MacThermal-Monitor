import Foundation
import MTCore
import MTHardware

/// Temperaturas publicadas como serviços IOHID (Apple Silicon).
public final class HIDTemperatureProvider: TemperatureProvider {
    public let providerID = "hid"
    private let hid: HIDTemperatureReading
    private var map: [String: SensorID] = [:]

    public init(hid: HIDTemperatureReading) { self.hid = hid }

    /// Cada evento IOHID obriga o firmware a amostrar o sensor (~1,5 ms de espera por serviço;
    /// ~90 ms e ~5 ms de CPU para 64 serviços no M4 Pro). Para cumprir o objetivo de < 1 % de
    /// CPU, estes sensores são atualizados no máximo a cada 10 segundos (medido — ver
    /// PERFORMANCE_REPORT.md).
    public var minimumReadInterval: TimeInterval { 10 }

    public func discover(profile: HardwareProfile, options: MonitoringOptions) -> DiscoveryResult {
        map.removeAll()
        let name = L10n.string("provider.name.hid")
        guard hid.isAvailable, profile.architecture == .appleSilicon else {
            return DiscoveryResult(sensors: [], rejected: [], status: ProviderStatus(
                id: providerID, name: name, health: .unavailable,
                detail: L10n.string("provider.hid.notApplicable"), sensorCount: 0))
        }
        let infos = hid.discover()
        let first = hid.readAll()
        var sensors: [SensorDescriptor] = []
        var rejected: [RejectedSensor] = []
        var excluded = 0
        for info in infos {
            let value = first[info.stableKey]
            let id = SensorID("hid.\(info.stableKey)")
            let suffix = info.sameNameCount > 1 ? " · #\(info.ordinal)" : ""
            switch SensorCatalog.classifyHID(name: info.name) {
            case .excluded:
                excluded += 1
                continue
            case .known(let c):
                if let v = value, v != 0, !ReadingValidator.temperatureRange.contains(v) {
                    rejected.append(RejectedSensor(source: .hid, technicalKey: info.stableKey,
                                                   reason: L10n.string("reject.outOfRange"),
                                                   rawValue: String(format: "%.2f", v)))
                    continue
                }
                let base = c.index.map { L10n.format(c.nameKey, $0) } ?? L10n.string(c.nameKey)
                sensors.append(SensorDescriptor(
                    id: id, source: .hid, category: c.category, name: base + suffix,
                    technicalKey: info.stableKey, confidence: .systemNamed,
                    includeInAggregates: c.aggregate, sortIndex: (c.index ?? 0) * 10 + info.ordinal))
                map[info.stableKey] = id
            case .unknown:
                guard options.includeUnidentified else { continue }
                guard let v = value, ReadingValidator.isPlausibleTemperature(v) else {
                    rejected.append(RejectedSensor(source: .hid, technicalKey: info.stableKey,
                                                   reason: L10n.string("reject.unidentifiedImplausible"),
                                                   rawValue: value.map { String(format: "%.2f", $0) }))
                    continue
                }
                sensors.append(SensorDescriptor(
                    id: id, source: .hid, category: .unidentified, name: info.name + suffix,
                    technicalKey: info.stableKey, confidence: .unidentified))
                map[info.stableKey] = id
            }
        }
        return DiscoveryResult(sensors: sensors, rejected: rejected, status: ProviderStatus(
            id: providerID, name: name, health: sensors.isEmpty ? .unavailable : .active,
            detail: L10n.format("provider.hid.detail", infos.count, sensors.count, excluded),
            sensorCount: sensors.count))
    }

    public func read() -> ProviderReadResult {
        var r = ProviderReadResult()
        let values = hid.readAll()
        for (key, id) in map {
            if let v = values[key] { r.values[id] = v } else { r.failed.insert(id) }
        }
        return r
    }

    public func recover() -> Bool { !hid.discover().isEmpty }
}

/// Temperatura reportada pelo controlador da bateria (AppleSmartBattery, IORegistry).
public final class BatteryTemperatureProvider: TemperatureProvider {
    public let providerID = "battery"
    private let reader: () -> Double?
    private var active = false

    public init(reader: @escaping () -> Double? = BatteryTemperatureReader.read) { self.reader = reader }

    public func discover(profile: HardwareProfile, options: MonitoringOptions) -> DiscoveryResult {
        let name = L10n.string("provider.name.battery")
        guard profile.hasBattery, let v = reader(), ReadingValidator.isPlausibleTemperature(v) else {
            active = false
            return DiscoveryResult(sensors: [], rejected: [], status: ProviderStatus(
                id: providerID, name: name, health: .unavailable,
                detail: L10n.string("provider.battery.none"), sensorCount: 0))
        }
        active = true
        let d = SensorDescriptor(id: .batteryGauge, source: .battery, category: .battery,
                                 name: L10n.string("sensor.battery.gauge"), technicalKey: "AppleSmartBattery.Temperature",
                                 confidence: .systemNamed, includeInAggregates: true)
        return DiscoveryResult(sensors: [d], rejected: [], status: ProviderStatus(
            id: providerID, name: name, health: .active, detail: "AppleSmartBattery", sensorCount: 1))
    }

    public func read() -> ProviderReadResult {
        var r = ProviderReadResult()
        guard active else { return r }
        if let v = reader() { r.values[.batteryGauge] = v } else { r.failed.insert(.batteryGauge) }
        return r
    }

    public func recover() -> Bool { true }
}
