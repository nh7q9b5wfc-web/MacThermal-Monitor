import Foundation
import Combine
import AppKit
import IOKit.ps
import MTCore
import MTHardware
import MTMonitoring
import MTHistory

/// Ponto único de acesso aos dados de monitorização para toda a interface.
/// Todas as vistas e a barra de menus partilham este armazém e, portanto, o mesmo recolhedor.
@MainActor
final class MonitorStore: ObservableObject {
    @Published private(set) var inventory = SensorInventory()
    @Published private(set) var snapshot = MonitorSnapshot.empty
    @Published private(set) var isOnBattery = false
    @Published private(set) var isPaused = false

    let profile: HardwareProfile
    let history: HistoryStore
    private let sampler: SensorSampler
    private var eventsTask: Task<Void, Never>?
    private var powerMonitor: PowerSourceMonitor?
    private var settings = AppSettings()

    /// Notificação síncrona de cada nova fotografia (alertas, barra de menus).
    let snapshots = PassthroughSubject<MonitorSnapshot, Never>()

    init(profile: HardwareProfile = HardwareDetector.detect(), history: HistoryStore = HistoryStore()) {
        self.profile = profile
        self.history = history
        let p = profile
        let h = history
        sampler = SensorSampler(makeEngine: { MonitoringEngine.live(profile: p) },
                                sink: { snap in h.append(snap) })
    }

    var effectiveInterval: TimeInterval {
        if settings.reduceOnBattery && isOnBattery { return max(settings.refreshInterval, settings.batteryInterval) }
        return settings.refreshInterval
    }

    func start(settings: AppSettings) {
        self.settings = settings
        isOnBattery = PowerSourceInfo.isOnBattery()
        powerMonitor = PowerSourceMonitor { [weak self] in
            Task { @MainActor in self?.powerSourceChanged() }
        }
        eventsTask = Task { [weak self, sampler] in
            for await event in sampler.events {
                guard let self else { return }
                switch event {
                case .inventory(let inv): self.inventory = inv
                case .snapshot(let s):
                    self.snapshot = s
                    self.snapshots.send(s)
                }
            }
        }
        let interval = effectiveInterval
        let options = MonitoringOptions(includeUnidentified: settings.showUnidentifiedSensors)
        Task { await sampler.start(interval: interval, options: options) }
    }

    func apply(settings new: AppSettings) {
        let old = settings
        settings = new
        if new.refreshInterval != old.refreshInterval || new.reduceOnBattery != old.reduceOnBattery
            || new.batteryInterval != old.batteryInterval {
            let i = effectiveInterval
            Task { await sampler.setInterval(i) }
        }
        if new.showUnidentifiedSensors != old.showUnidentifiedSensors {
            let o = MonitoringOptions(includeUnidentified: new.showUnidentifiedSensors)
            Task { await sampler.setOptions(o) }
        }
    }

    private func powerSourceChanged() {
        let now = PowerSourceInfo.isOnBattery()
        guard now != isOnBattery else { return }
        isOnBattery = now
        let i = effectiveInterval
        Task { await sampler.setInterval(i) }
    }

    /// Suspende a recolha (repouso do computador).
    func pause() {
        isPaused = true
        Task { await sampler.pause() }
    }

    /// Retoma a recolha (despertar), com uma leitura imediata.
    func resume() {
        isPaused = false
        Task {
            await sampler.sampleNow()
            await sampler.resume()
        }
    }

    func rediscover() {
        Task { await sampler.rediscover() }
    }

    func stop() {
        eventsTask?.cancel()
        Task { await sampler.stop() }
    }

    // MARK: Consulta

    func descriptor(_ id: SensorID) -> SensorDescriptor? { inventory.descriptor(id) }

    func reading(_ id: SensorID) -> SensorReading? { snapshot.readings[id] }

    var hasData: Bool { snapshot.timestamp != .distantPast }
}

/// Notificação de alterações da fonte de alimentação (IOKit.ps, API pública).
final class PowerSourceMonitor {
    private var source: CFRunLoopSource?
    private let callback: () -> Void

    init(_ callback: @escaping () -> Void) {
        self.callback = callback
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let src = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            Unmanaged<PowerSourceMonitor>.fromOpaque(ctx).takeUnretainedValue().callback()
        }, context)?.takeRetainedValue() {
            source = src
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
        }
    }

    deinit {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode) }
    }
}
