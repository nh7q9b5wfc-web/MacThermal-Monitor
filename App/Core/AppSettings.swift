import Foundation
import MTCore

/// Indicadores que podem ser apresentados (barra de menus, cartões, alertas).
enum Metric: Codable, Hashable, Sendable {
    case cpu
    case cpuMax
    case gpu
    case gpuMax
    case soc
    case ssd
    case battery
    case memory
    case neuralEngine
    case fan(Int)
    case thermalState
    case sensor(SensorID)

    /// Identificador estável (usado em preferências e regras de alerta).
    var key: String {
        switch self {
        case .cpu: return "metric.cpu"
        case .cpuMax: return "metric.cpuMax"
        case .gpu: return "metric.gpu"
        case .gpuMax: return "metric.gpuMax"
        case .soc: return "metric.soc"
        case .ssd: return "metric.ssd"
        case .battery: return "metric.battery"
        case .memory: return "metric.memory"
        case .neuralEngine: return "metric.neuralEngine"
        case .fan(let i): return "metric.fan.\(i)"
        case .thermalState: return "metric.thermalState"
        case .sensor(let id): return "sensor.\(id.rawValue)"
        }
    }

    static let standardTemperatureMetrics: [Metric] = [.cpu, .cpuMax, .gpu, .gpuMax, .soc, .ssd, .memory, .battery, .neuralEngine]

    /// Categoria usada para cores e limites por omissão.
    var category: SensorCategory? {
        switch self {
        case .cpu, .cpuMax: return .cpu
        case .gpu, .gpuMax: return .gpu
        case .soc: return .soc
        case .ssd: return .storage
        case .battery: return .battery
        case .memory: return .memory
        case .neuralEngine: return .neuralEngine
        case .fan: return .fan
        case .thermalState, .sensor: return nil
        }
    }
}

struct MenuBarItem: Codable, Hashable, Identifiable, Sendable {
    var metric: Metric
    var enabled: Bool
    var id: String { metric.key }
}

enum MenuBarStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Uma linha: "CPU 48°C | GPU 42°C"
    case detailed
    /// Nome pequeno por cima do valor (poupa largura — útil em portáteis com notch).
    case compact
    var id: String { rawValue }
}

struct MenuBarSettings: Codable, Hashable, Sendable {
    var items: [MenuBarItem] = [
        MenuBarItem(metric: .cpu, enabled: true),
        MenuBarItem(metric: .gpu, enabled: true),
        MenuBarItem(metric: .fan(0), enabled: false),
        MenuBarItem(metric: .cpuMax, enabled: false),
        MenuBarItem(metric: .gpuMax, enabled: false),
        MenuBarItem(metric: .soc, enabled: false),
        MenuBarItem(metric: .ssd, enabled: false),
        MenuBarItem(metric: .memory, enabled: false),
        MenuBarItem(metric: .battery, enabled: false),
        MenuBarItem(metric: .thermalState, enabled: false),
    ]
    var style: MenuBarStyle = .detailed
    var showIcons = false
    var showNames = true
    var showUnits = true
    var decimals = 0
    var useColors = true
    var iconOnly = false
    var showAppIcon = true
    var maxVisible = 4
    var separator = true
}

enum AppearanceMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case system, light, dark
    var id: String { rawValue }
}

enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case portuguese = "pt-PT"
    case english = "en"
    var id: String { rawValue }
}

enum HistoryRetention: Int, Codable, CaseIterable, Identifiable, Sendable {
    case oneHour = 3600
    case sixHours = 21600
    case twentyFourHours = 86400
    var id: Int { rawValue }
}

struct AlertSettings: Codable, Hashable, Sendable {
    var notificationsEnabled = false
    var soundEnabled = false
    var thermalStateAlert = true
    var renotifyMinutes: Double = 10
    var minimumDuration: Double = 10
    var hysteresis: Double = 5
    /// Limites em °C por indicador. Sugestões configuráveis — não são especificações oficiais da Apple.
    var thresholds: [String: Double] = AlertSettings.suggestedThresholds
    /// Indicadores com alerta ativo.
    var enabledMetrics: Set<String> = []
    /// Regras para sensores individuais (SensorID → limite °C).
    var sensorThresholds: [String: Double] = [:]

    static let suggestedThresholds: [String: Double] = [
        Metric.cpu.key: 95, Metric.cpuMax.key: 100, Metric.gpu.key: 95, Metric.gpuMax.key: 100,
        Metric.soc.key: 95, Metric.ssd.key: 70, Metric.battery.key: 45, Metric.memory.key: 85,
        Metric.neuralEngine.key: 95,
    ]

    func threshold(for metric: Metric) -> Double? {
        if case .sensor(let id) = metric { return sensorThresholds[id.rawValue] }
        return thresholds[metric.key] ?? Self.suggestedThresholds[metric.key]
    }
}

/// Preferências da aplicação (persistidas em UserDefaults como JSON).
/// A descodificação tolera campos em falta, permitindo evoluir o formato sem perder preferências.
struct AppSettings: Codable, Hashable, Sendable {
    // Geral
    var showDockIcon = true
    var openMainWindowAtLaunch = true
    var appearance: AppearanceMode = .system
    var language: AppLanguage = .system
    // Sensores
    var refreshInterval: Double = 2
    var reduceOnBattery = true
    var batteryInterval: Double = 5
    var temperatureUnit: TemperatureUnit = .celsius
    var showUnavailableSensors = false
    var showUnidentifiedSensors = false
    var showTechnicalIDs = false
    var favoriteSensors: [SensorID] = []
    var hiddenSensors: Set<SensorID> = []
    // Barra de menus
    var menuBar = MenuBarSettings()
    // Alertas
    var alerts = AlertSettings()
    // Histórico
    var historyRetention: HistoryRetention = .twentyFourHours
    var persistentHistory = false

    static let refreshChoices: [Double] = [1, 2, 5, 10, 30, 60]

    init() {}

    init(from decoder: Decoder) throws {
        let d = AppSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? def }
        showDockIcon = v(.showDockIcon, d.showDockIcon)
        openMainWindowAtLaunch = v(.openMainWindowAtLaunch, d.openMainWindowAtLaunch)
        appearance = v(.appearance, d.appearance)
        language = v(.language, d.language)
        refreshInterval = v(.refreshInterval, d.refreshInterval)
        reduceOnBattery = v(.reduceOnBattery, d.reduceOnBattery)
        batteryInterval = v(.batteryInterval, d.batteryInterval)
        temperatureUnit = v(.temperatureUnit, d.temperatureUnit)
        showUnavailableSensors = v(.showUnavailableSensors, d.showUnavailableSensors)
        showUnidentifiedSensors = v(.showUnidentifiedSensors, d.showUnidentifiedSensors)
        showTechnicalIDs = v(.showTechnicalIDs, d.showTechnicalIDs)
        favoriteSensors = v(.favoriteSensors, d.favoriteSensors)
        hiddenSensors = v(.hiddenSensors, d.hiddenSensors)
        menuBar = v(.menuBar, d.menuBar)
        alerts = v(.alerts, d.alerts)
        historyRetention = v(.historyRetention, d.historyRetention)
        persistentHistory = v(.persistentHistory, d.persistentHistory)
        if !Self.refreshChoices.contains(refreshInterval) { refreshInterval = d.refreshInterval }
    }
}

/// Persistência e publicação das preferências.
@MainActor
final class SettingsStore: ObservableObject {
    static let defaultsKey = "MacThermalMonitor.Settings.v1"
    private let defaults: UserDefaults

    @Published var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            save()
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.defaultsKey),
           let s = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = s
        } else {
            settings = AppSettings()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }

    func resetToDefaults() {
        settings = AppSettings()
    }
}
