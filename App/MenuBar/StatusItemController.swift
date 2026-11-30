import AppKit
import SwiftUI
import Combine
import MTCore

/// Ícone e indicadores na barra de menus + painel de acesso rápido (NSPopover).
///
/// Escolha técnica: NSStatusItem (AppKit) em vez de MenuBarExtra (SwiftUI) — permite desenhar
/// vários indicadores com cores, largura fixa e estilo compacto, e controlar o ciclo de vida do
/// painel (a vista SwiftUI só existe enquanto o painel está aberto, evitando trabalho gráfico
/// desnecessário).
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let coordinator: AppCoordinator
    private var cancellables: Set<AnyCancellable> = []
    private var lastSegments: [MenuBarSegment] = []
    private var lastConfigHash = 0

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        super.init()
        popover.behavior = .transient
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        popover.delegate = self

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageOnly
        }
        statusItem.autosaveName = "MacThermalMonitor.StatusItem"
        // Mudança de modo claro/escuro: redesenho imediato. (Não se observa `effectiveAppearance`
        // por KVO: alterar a imagem do botão emite notificações dessa propriedade e criava um ciclo.)
        DistributedNotificationCenter.default()
            .publisher(for: Notification.Name("AppleInterfaceThemeChangedNotification"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh(force: true) }
            .store(in: &cancellables)

        coordinator.monitor.snapshots
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)
        coordinator.settingsStore.$settings
            .dropFirst()
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.refresh(force: true) }
            }
            .store(in: &cancellables)
        coordinator.monitor.$inventory
            .sink { [weak self] _ in self?.refresh(force: true) }
            .store(in: &cancellables)
        refresh(force: true)
    }

    // MARK: Desenho

    func refresh(force: Bool = false) {
        guard let button = statusItem.button else { return }
        let settings = coordinator.settingsStore.settings
        let mb = settings.menuBar
        let segments = mb.iconOnly ? [] : buildSegments(settings: settings)
        var hasher = Hasher()
        hasher.combine(mb)
        hasher.combine(settings.temperatureUnit)
        hasher.combine(button.effectiveAppearance.name.rawValue)
        let configHash = hasher.finalize()
        // Evita redesenhar quando nada mudou visualmente.
        if !force && segments == lastSegments && configHash == lastConfigHash { return }
        lastSegments = segments
        lastConfigHash = configHash

        button.image = MenuBarRenderer.render(
            segments: segments, style: mb.style, showAppIcon: mb.showAppIcon || mb.iconOnly,
            separator: mb.separator, colored: mb.useColors, appearance: button.effectiveAppearance)
        let label = segments.isEmpty
            ? "MacThermal Monitor"
            : "MacThermal Monitor: " + segments.map(\.accessibility).joined(separator: ", ")
        button.setAccessibilityLabel(label)
        button.toolTip = segments.isEmpty ? "MacThermal Monitor" : segments.map(\.accessibility).joined(separator: "\n")
    }

    private func buildSegments(settings: AppSettings) -> [MenuBarSegment] {
        let mb = settings.menuBar
        let monitor = coordinator.monitor
        let inv = monitor.inventory
        let snap = monitor.snapshot
        let fmt = ValueFormatter(unit: settings.temperatureUnit, decimals: mb.decimals, showUnit: mb.showUnits)
        var out: [MenuBarSegment] = []
        for item in mb.items where item.enabled {
            if out.count >= max(1, mb.maxVisible) { break }
            let metric = item.metric
            let name = mb.showNames ? MetricText.short(metric, inventory: inv) : nil
            let symbol = mb.showIcons ? MetricText.symbol(metric) : nil
            if case .thermalState = metric {
                let p = snap.thermalPressure
                let value = monitor.hasData ? p.localizedName : "—"
                let template = ThermalPressure.allCases.map(\.localizedName).max { $0.count < $1.count } ?? value
                out.append(MenuBarSegment(symbol: symbol, name: name, value: value, widthTemplate: template,
                                          level: ThermalLevel.forPressure(p),
                                          accessibility: "\(MetricText.title(metric)): \(value)"))
                continue
            }
            guard let id = MetricResolver.sensorID(for: metric, inventory: inv),
                  let d = inv.descriptor(id) else { continue }
            let v = snap.value(id)
            let value: String
            let template: String
            let level: ThermalLevel
            if d.kind == .fanSpeed {
                value = fmt.rpm(v)
                template = mb.showUnits ? "8888 RPM" : "8888"
                level = .normal
            } else {
                value = fmt.temperature(v)
                let sample = settings.temperatureUnit == .celsius ? 88.0 : 37.0
                template = ValueFormatter(unit: settings.temperatureUnit, decimals: mb.decimals, showUnit: mb.showUnits)
                    .temperature(sample).replacingOccurrences(of: "1", with: "8")
                let threshold = settings.alerts.threshold(for: metric)
                    ?? metric.category.flatMap { AlertSettings.suggestedThresholds[Metric.key(for: $0)] }
                level = ThermalLevel.forTemperature(v, threshold: threshold)
            }
            let spoken = d.kind == .fanSpeed ? fmt.rpm(v) : ValueFormatter(unit: settings.temperatureUnit, decimals: 0).temperature(v)
            out.append(MenuBarSegment(symbol: symbol, name: name, value: value, widthTemplate: template, level: level,
                                      accessibility: "\(MetricText.title(metric, inventory: inv)) \(spoken)"))
        }
        return out
    }

    // MARK: Painel

    /// Abre o painel programaticamente (usado em testes de QA: argumento `--qa-show-popover`).
    func showPopover() {
        guard let button = statusItem.button, !popover.isShown else { return }
        togglePopover(button)
    }

    @objc private func togglePopover(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu()
            return
        }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            let root = PopoverView()
                .environmentObject(coordinator)
                .environmentObject(coordinator.monitor)
                .environmentObject(coordinator.settingsStore)
                .environmentObject(coordinator.alerts)
            let hosting = NSHostingController(rootView: root)
            // O tamanho é calculado ANTES de mostrar e acompanhado depois (preferredContentSize):
            // evita que o painel cresça para fora do ecrã após abrir.
            hosting.sizingOptions = [.preferredContentSize]
            hosting.view.layoutSubtreeIfNeeded()
            popover.contentViewController = hosting
            popover.contentSize = hosting.view.fittingSize
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func closePopover() {
        if popover.isShown { popover.performClose(nil) }
    }

    func popoverDidClose(_ notification: Notification) {
        // Liberta a vista SwiftUI: sem atualizações gráficas enquanto o painel está fechado.
        popover.contentViewController = nil
    }

    private func showContextMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: String(localized: "Open MacThermal Monitor"), action: #selector(openMain), keyEquivalent: "").target = self
        menu.addItem(withTitle: String(localized: "Settings…"), action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Quit MacThermal Monitor"), action: #selector(quit), keyEquivalent: "q").target = self
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func openMain() { coordinator.showMainWindow() }
    @objc private func openSettings() { coordinator.showSettings() }
    @objc private func quit() { NSApp.terminate(nil) }
}

extension Metric {
    static func key(for category: SensorCategory) -> String {
        switch category {
        case .cpu, .cpuPerformance, .cpuEfficiency: return Metric.cpu.key
        case .gpu: return Metric.gpu.key
        case .soc: return Metric.soc.key
        case .storage: return Metric.ssd.key
        case .battery: return Metric.battery.key
        case .memory: return Metric.memory.key
        case .neuralEngine: return Metric.neuralEngine.key
        default: return ""
        }
    }
}
