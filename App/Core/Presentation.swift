import SwiftUI
import MTCore

/// Resolução de indicadores para sensores concretos (adapta-se ao hardware detetado).
enum MetricResolver {
    static func sensorID(for metric: Metric, inventory: SensorInventory) -> SensorID? {
        func has(_ id: SensorID) -> Bool { inventory.descriptor(id) != nil }
        func firstAggregate(_ cats: [SensorCategory]) -> SensorID? {
            inventory.sensors.first { cats.contains($0.category) && $0.includeInAggregates && $0.aggregation == .measured }?.id
                ?? inventory.sensors.first { cats.contains($0.category) && $0.aggregation == .measured && $0.kind == .temperature }?.id
        }
        func agg(_ c: SensorCategory, _ a: Aggregation, fallback: [SensorCategory]) -> SensorID? {
            let id = SensorID.derived(c, a)
            return has(id) ? id : firstAggregate(fallback)
        }
        switch metric {
        case .cpu: return agg(.cpu, .average, fallback: [.cpu, .cpuPerformance, .cpuEfficiency])
        case .cpuMax: return agg(.cpu, .maximum, fallback: [.cpu, .cpuPerformance, .cpuEfficiency])
        case .gpu: return agg(.gpu, .average, fallback: [.gpu])
        case .gpuMax: return agg(.gpu, .maximum, fallback: [.gpu])
        case .soc: return agg(.soc, .average, fallback: [.soc])
        case .ssd: return agg(.storage, .maximum, fallback: [.storage])
        case .memory: return agg(.memory, .average, fallback: [.memory])
        case .neuralEngine: return agg(.neuralEngine, .average, fallback: [.neuralEngine])
        case .battery:
            if has(.batteryGauge) { return .batteryGauge }
            return agg(.battery, .average, fallback: [.battery])
        case .fan(let i): return has(.fan(i)) ? .fan(i) : nil
        case .thermalState: return nil
        case .sensor(let id): return has(id) ? id : nil
        }
    }

    /// Indicadores disponíveis neste computador.
    static func availableMetrics(inventory: SensorInventory) -> [Metric] {
        var list = Metric.standardTemperatureMetrics.filter { sensorID(for: $0, inventory: inventory) != nil }
        list += inventory.fans.map { Metric.fan($0.index) }
        list.append(.thermalState)
        return list
    }
}

/// Textos e símbolos dos indicadores.
enum MetricText {
    static func title(_ m: Metric, inventory: SensorInventory? = nil) -> String {
        switch m {
        case .cpu: return String(localized: "CPU temperature")
        case .cpuMax: return String(localized: "CPU maximum")
        case .gpu: return String(localized: "GPU temperature")
        case .gpuMax: return String(localized: "GPU maximum")
        case .soc: return String(localized: "SoC temperature")
        case .ssd: return String(localized: "SSD temperature")
        case .battery: return String(localized: "Battery temperature")
        case .memory: return String(localized: "Memory temperature")
        case .neuralEngine: return String(localized: "Neural Engine temperature")
        case .fan(let i): return String(localized: "Fan \(i + 1) speed")
        case .thermalState: return String(localized: "Thermal state")
        case .sensor(let id): return inventory?.descriptor(id)?.name ?? id.rawValue
        }
    }

    /// Nome curto para a barra de menus.
    static func short(_ m: Metric, inventory: SensorInventory? = nil) -> String {
        switch m {
        case .cpu: return "CPU"
        case .cpuMax: return String(localized: "CPU MAX")
        case .gpu: return "GPU"
        case .gpuMax: return String(localized: "GPU MAX")
        case .soc: return "SoC"
        case .ssd: return "SSD"
        case .battery: return String(localized: "BAT")
        case .memory: return String(localized: "MEM")
        case .neuralEngine: return "ANE"
        case .fan(let i):
            let count = inventory?.fans.count ?? 1
            return count > 1 ? String(localized: "FAN \(i + 1)") : String(localized: "FAN")
        case .thermalState: return String(localized: "THERMAL")
        case .sensor(let id):
            let key = inventory?.descriptor(id)?.technicalKey ?? id.rawValue
            return String(key.prefix(6))
        }
    }

    static func symbol(_ m: Metric) -> String {
        switch m {
        case .fan: return "fan"
        case .thermalState: return "thermometer.medium"
        case .sensor: return "thermometer.medium"
        default: return m.category?.symbolName ?? "thermometer.medium"
        }
    }
}

/// Nível térmico relativo ao limite configurado (para cores indicativas).
enum ThermalLevel: Int, Comparable {
    case normal, warm, hot
    static func < (l: ThermalLevel, r: ThermalLevel) -> Bool { l.rawValue < r.rawValue }

    static func forTemperature(_ celsius: Double?, threshold: Double?) -> ThermalLevel {
        guard let c = celsius, let t = threshold else { return .normal }
        if c >= t { return .hot }
        if c >= t - 10 { return .warm }
        return .normal
    }

    static func forPressure(_ p: ThermalPressure) -> ThermalLevel {
        switch p {
        case .nominal: return .normal
        case .fair: return .warm
        case .serious, .critical: return .hot
        }
    }

    var color: Color {
        switch self {
        case .normal: return .primary
        case .warm: return .orange
        case .hot: return .red
        }
    }

    var nsColor: NSColor? {
        switch self {
        case .normal: return nil
        case .warm: return .systemOrange
        case .hot: return .systemRed
        }
    }
}

extension ThermalPressure {
    var color: Color {
        switch self {
        case .nominal: return .green
        case .fair: return .yellow
        case .serious: return .orange
        case .critical: return .red
        }
    }
}

/// Cor contínua para temperaturas (azul → verde → laranja → vermelho), usada em gráficos.
enum TemperatureTint {
    static func color(_ celsius: Double?) -> Color {
        guard let c = celsius else { return .secondary }
        switch c {
        case ..<40: return .blue
        case ..<60: return .teal
        case ..<75: return .green
        case ..<90: return .orange
        default: return .red
        }
    }
}

extension AppSettings {
    var formatter: ValueFormatter {
        ValueFormatter(unit: temperatureUnit, decimals: 0, showUnit: true)
    }
    var preciseFormatter: ValueFormatter {
        ValueFormatter(unit: temperatureUnit, decimals: 1, showUnit: true)
    }
}
