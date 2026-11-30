import AppKit
import UserNotifications
import MTCore
import MTAlerts

struct ActiveAlert: Identifiable, Equatable {
    var id: String
    var title: String
    var value: Double
    var threshold: Double
    var since: Date
}

/// Liga o avaliador de alertas às notificações do macOS, ao som e aos avisos na interface.
/// Nunca atua sobre o hardware.
@MainActor
final class AlertCoordinator: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var activeAlerts: [ActiveAlert] = []
    @Published private(set) var authorization: UNAuthorizationStatus = .notDetermined
    @Published private(set) var lastEvent: String?

    private var evaluator = AlertEvaluator()
    private var lastPressure: ThermalPressure = .nominal
    private var lastPressureNotification: Date?
    private lazy var center = UNUserNotificationCenter.current()

    override init() {
        super.init()
    }

    func activate() {
        center.delegate = self
        refreshAuthorization()
    }

    func refreshAuthorization() {
        center.getNotificationSettings { s in
            let status = s.authorizationStatus
            Task { @MainActor in self.authorization = status }
        }
    }

    func requestAuthorization() {
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in
            Task { @MainActor in self.refreshAuthorization() }
        }
    }

    /// Regras derivadas das preferências.
    static func rules(from a: AlertSettings) -> [(rule: AlertRule, metric: Metric)] {
        var out: [(AlertRule, Metric)] = []
        for m in Metric.standardTemperatureMetrics where a.enabledMetrics.contains(m.key) {
            guard let t = a.threshold(for: m) else { continue }
            out.append((AlertRule(id: m.key, enabled: true, threshold: t, hysteresis: a.hysteresis,
                                  minimumDuration: a.minimumDuration), m))
        }
        for (raw, t) in a.sensorThresholds {
            let m = Metric.sensor(SensorID(raw))
            out.append((AlertRule(id: m.key, enabled: true, threshold: t, hysteresis: a.hysteresis,
                                  minimumDuration: a.minimumDuration), m))
        }
        return out
    }

    func process(snapshot: MonitorSnapshot, inventory: SensorInventory, settings: AppSettings) {
        let a = settings.alerts
        evaluator.renotifyInterval = a.renotifyMinutes * 60
        let rules = Self.rules(from: a)
        let activeIDs = Set(rules.map(\.rule.id))
        var alerts = activeAlerts.filter { activeIDs.contains($0.id) }

        for (rule, metric) in rules {
            let value = MetricResolver.sensorID(for: metric, inventory: inventory).flatMap { snapshot.value($0) }
            guard let event = evaluator.evaluate(rule: rule, value: value, now: snapshot.timestamp) else {
                if let v = value, let i = alerts.firstIndex(where: { $0.id == rule.id }) { alerts[i].value = v }
                continue
            }
            let title = MetricText.title(metric, inventory: inventory)
            switch event.kind {
            case .triggered, .reminder:
                if let i = alerts.firstIndex(where: { $0.id == rule.id }) {
                    alerts[i].value = event.value
                } else {
                    alerts.append(ActiveAlert(id: rule.id, title: title, value: event.value,
                                              threshold: rule.threshold, since: event.date))
                }
                notify(title: title, value: event.value, threshold: rule.threshold, settings: settings)
            case .cleared:
                alerts.removeAll { $0.id == rule.id }
            }
        }
        // Estados que ficaram ativos sem notificação (dentro do intervalo mínimo) também são mostrados.
        for (rule, metric) in rules where evaluator.state(rule.id).phase == .active && !alerts.contains(where: { $0.id == rule.id }) {
            let v = MetricResolver.sensorID(for: metric, inventory: inventory).flatMap { snapshot.value($0) } ?? rule.threshold
            alerts.append(ActiveAlert(id: rule.id, title: MetricText.title(metric, inventory: inventory), value: v,
                                      threshold: rule.threshold, since: evaluator.state(rule.id).since ?? snapshot.timestamp))
        }
        if alerts != activeAlerts { activeAlerts = alerts }

        // Estado térmico do macOS (não é uma temperatura).
        let p = snapshot.thermalPressure
        if a.thermalStateAlert, p >= .serious, lastPressure < .serious {
            let cooldown = a.renotifyMinutes * 60
            if lastPressureNotification.map({ snapshot.timestamp.timeIntervalSince($0) >= cooldown }) ?? true {
                lastPressureNotification = snapshot.timestamp
                send(title: String(localized: "Thermal state: \(p.localizedName)"), body: p.localizedDescription, settings: settings)
            }
        }
        lastPressure = p
    }

    private func notify(title: String, value: Double, threshold: Double, settings: AppSettings) {
        let f = ValueFormatter(unit: settings.temperatureUnit, decimals: 0)
        let body = String(localized: "\(title) reached \(f.temperature(value)) (limit: \(f.temperature(threshold))).")
        send(title: String(localized: "High temperature"), body: body, settings: settings)
    }

    private func send(title: String, body: String, settings: AppSettings) {
        lastEvent = "\(title) — \(body)"
        if settings.alerts.soundEnabled {
            (NSSound(named: NSSound.Name("Funk")) ?? NSSound(named: NSSound.Name("Ping")))?.play()
        }
        guard settings.alerts.notificationsEnabled else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = nil // o som é controlado pela opção própria
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        center.add(req)
    }

    func reset() {
        evaluator.reset()
        activeAlerts = []
    }

    // Apresentar notificações também com a aplicação em primeiro plano.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }
}
