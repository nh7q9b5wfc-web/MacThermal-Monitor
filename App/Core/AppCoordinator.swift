import AppKit
import SwiftUI
import Combine
import ServiceManagement
import UniformTypeIdentifiers
import MTCore
import MTHistory

/// Secções da janela principal.
enum MainSection: String, CaseIterable, Identifiable, Hashable {
    case overview, temperatures, fans, history, system, settings
    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .overview: return "Overview"
        case .temperatures: return "Temperatures"
        case .fans: return "Fans"
        case .history: return "History"
        case .system: return "System information"
        case .settings: return "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .temperatures: return "thermometer.medium"
        case .fans: return "fan"
        case .history: return "chart.xyaxis.line"
        case .system: return "info.circle"
        case .settings: return "gearshape"
        }
    }
}

/// Coordena os armazéns partilhados, janelas e ações globais.
@MainActor
final class AppCoordinator: ObservableObject {
    let settingsStore: SettingsStore
    let monitor: MonitorStore
    let alerts: AlertCoordinator
    let historyController: HistoryController
    @Published var selectedSection: MainSection = .overview
    @Published var selectedSettingsTab: SettingsTab = .general

    var mainWindow: MainWindowController?
    var settingsWindow: SettingsWindowController?
    weak var statusItem: StatusItemController?
    private var cancellables: Set<AnyCancellable> = []

    init() {
        settingsStore = SettingsStore()
        monitor = MonitorStore()
        alerts = AlertCoordinator()
        historyController = HistoryController(history: monitor.history)
    }

    func start() {
        let s = settingsStore.settings
        historyController.configure(persistent: s.persistentHistory, retention: s.historyRetention)
        monitor.start(settings: s)
        alerts.activate()

        monitor.snapshots
            .sink { [weak self] snap in
                guard let self else { return }
                self.alerts.process(snapshot: snap, inventory: self.monitor.inventory, settings: self.settingsStore.settings)
            }
            .store(in: &cancellables)

        settingsStore.$settings
            .removeDuplicates()
            .sink { [weak self] new in self?.apply(new) }
            .store(in: &cancellables)

        monitor.$inventory
            .sink { [weak self] inv in self?.normalizeMenuBarItems(inv) }
            .store(in: &cancellables)
    }

    /// Acrescenta (desativados) indicadores para todas as ventoinhas detetadas.
    private func normalizeMenuBarItems(_ inv: SensorInventory) {
        var items = settingsStore.settings.menuBar.items
        var changed = false
        for fan in inv.fans where !items.contains(where: { $0.metric == .fan(fan.index) }) {
            items.append(MenuBarItem(metric: .fan(fan.index), enabled: false))
            changed = true
        }
        if changed { settingsStore.settings.menuBar.items = items }
    }

    private func apply(_ s: AppSettings) {
        monitor.apply(settings: s)
        historyController.configure(persistent: s.persistentHistory, retention: s.historyRetention)
        applyAppearance(s.appearance)
        applyDockIcon(s.showDockIcon)
    }

    func applyAppearance(_ mode: AppearanceMode) {
        switch mode {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    func applyDockIcon(_ show: Bool) {
        let policy: NSApplication.ActivationPolicy = show ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        if !show {
            // Ao ocultar o ícone do Dock, mantém visíveis as janelas abertas.
            DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) }
        }
    }

    // MARK: Janelas

    func showMainWindow(section: MainSection? = nil) {
        statusItem?.closePopover()
        if let section { selectedSection = section }
        if mainWindow == nil { mainWindow = MainWindowController(coordinator: self) }
        mainWindow?.show()
    }

    func showSettings(tab: SettingsTab? = nil) {
        statusItem?.closePopover()
        if let tab { selectedSettingsTab = tab }
        if settingsWindow == nil { settingsWindow = SettingsWindowController(coordinator: self) }
        settingsWindow?.show()
    }

    // MARK: Exportações

    func exportCSV(sensors: [SensorID]? = nil, range: HistoryRange = .twentyFourHours) {
        let inv = monitor.inventory
        let ids = sensors ?? inv.sensors.map(\.id)
        let series = ids.compactMap { id -> (SensorDescriptor, [HistoryPoint])? in
            guard let d = inv.descriptor(id) else { return nil }
            return (d, monitor.history.series(id, range: range.seconds, maxPoints: 100_000))
        }
        let csv = CSVExporter.make(series: series, unit: settingsStore.settings.temperatureUnit)
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        save(data: Data(csv.utf8), suggestedName: "MacThermal-\(f.string(from: Date())).csv", type: .commaSeparatedText)
    }

    func exportDiagnostics() {
        let report = DiagnosticsReport.make(monitor: monitor, settings: settingsStore.settings,
                                            history: historyController)
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        save(data: Data(report.utf8), suggestedName: "MacThermal-Diagnostico-\(f.string(from: Date())).txt", type: .plainText)
    }

    private func save(data: Data, suggestedName: String, type: UTType) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = suggestedName
        panel.allowedContentTypes = [type]
        panel.canCreateDirectories = true
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                let alert = NSAlert(error: error)
                alert.runModal()
            }
        }
    }

    // MARK: Idioma

    func setLanguage(_ lang: AppLanguage) {
        settingsStore.settings.language = lang
        switch lang {
        case .system: UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        default: UserDefaults.standard.set([lang.rawValue], forKey: "AppleLanguages")
        }
    }

    func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        let url = Bundle.main.bundleURL
        historyController.saveIfNeeded()
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}

/// Arranque automático com o macOS (SMAppService, API pública — macOS 13+).
enum LaunchAtLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
    static var requiresApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    /// Estado legível do item de início de sessão (diagnóstico).
    static var statusDescription: String {
        switch SMAppService.mainApp.status {
        case .enabled: return String(localized: "Enabled")
        case .requiresApproval: return String(localized: "Requires approval in System Settings")
        case .notRegistered: return String(localized: "Not registered")
        case .notFound: return String(localized: "Not found (move the app to the Applications folder)")
        @unknown default: return String(localized: "Unknown")
        }
    }

    static func set(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

/// Persistência opcional do histórico (gravação periódica fora da thread principal).
@MainActor
final class HistoryController: ObservableObject {
    let history: HistoryStore
    let persistence = HistoryPersistence(fileURL: HistoryPersistence.defaultURL())
    @Published private(set) var lastError: String?
    @Published private(set) var lastSave: Date?
    private(set) var persistent = false
    private(set) var retention: HistoryRetention = .twentyFourHours
    private var timer: Timer?
    private var restored = false

    init(history: HistoryStore) { self.history = history }

    func configure(persistent: Bool, retention: HistoryRetention) {
        self.retention = retention
        guard persistent != self.persistent || (persistent && timer == nil) else { return }
        self.persistent = persistent
        timer?.invalidate()
        timer = nil
        guard persistent else { return }
        if !restored {
            restored = true
            do {
                if let state = try persistence.load() {
                    history.restore(state, maxAge: TimeInterval(retention.rawValue))
                }
            } catch {
                lastError = String(describing: error)
            }
        }
        // Gravação a cada 5 minutos, com tolerância generosa (coalescência de temporizadores).
        let t = Timer(timeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.saveIfNeeded() }
        }
        t.tolerance = 60
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func saveIfNeeded() {
        guard persistent else { return }
        let state = history.persistedState()
        let p = persistence
        Task.detached(priority: .utility) {
            let failure: String?
            do { try p.save(state); failure = nil } catch { failure = String(describing: error) }
            await MainActor.run {
                self.lastError = failure
                if failure == nil { self.lastSave = Date() }
            }
        }
    }

    /// Gravação síncrona (ao terminar a aplicação).
    func saveNow() {
        guard persistent else { return }
        do { try persistence.save(history.persistedState()); lastSave = Date() } catch { lastError = String(describing: error) }
    }

    func clearAll() {
        history.clear()
        persistence.delete()
    }
}
