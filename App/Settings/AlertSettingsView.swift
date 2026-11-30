import SwiftUI
import UserNotifications
import MTCore

struct AlertSettingsView: View {
    @EnvironmentObject private var store: SettingsStore
    @EnvironmentObject private var monitor: MonitorStore
    @EnvironmentObject private var alerts: AlertCoordinator

    private var unit: TemperatureUnit { store.settings.temperatureUnit }

    var body: some View {
        Form {
            Section {
                Toggle("macOS notifications", isOn: Binding(get: { store.settings.alerts.notificationsEnabled }, set: { on in
                    store.settings.alerts.notificationsEnabled = on
                    if on { alerts.requestAuthorization() }
                }))
                if store.settings.alerts.notificationsEnabled && alerts.authorization == .denied {
                    HStack {
                        Text("Notifications are disabled for MacThermal Monitor in System Settings.")
                            .font(.caption).foregroundStyle(.orange)
                        Button("Open Notification Settings") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                }
                Toggle("Play a sound", isOn: $store.settings.alerts.soundEnabled)
                Toggle("Alert when the macOS thermal state becomes Serious or Critical", isOn: $store.settings.alerts.thermalStateAlert)
            } header: {
                Text("Alert methods")
            } footer: {
                Text("Alerts are also shown in the main window and in the menu bar panel. Alerts never change fan speeds or any hardware setting.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                ForEach(Metric.standardTemperatureMetrics.filter(isAvailable), id: \.self) { m in
                    thresholdRow(m)
                }
            } header: {
                Text("Limits per component")
            } footer: {
                Text("Suggested limits are only configurable starting points. They are not official Apple specifications and do not apply universally to every Mac; adjust them to your model and usage.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Individual sensors") {
                ForEach(store.settings.alerts.sensorThresholds.keys.sorted(), id: \.self) { raw in
                    let id = SensorID(raw)
                    HStack {
                        Text(monitor.descriptor(id)?.name ?? raw)
                        Spacer()
                        temperatureField(Binding(
                            get: { store.settings.alerts.sensorThresholds[raw] ?? 90 },
                            set: { store.settings.alerts.sensorThresholds[raw] = $0 }))
                        Button {
                            store.settings.alerts.sensorThresholds[raw] = nil
                        } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(Text("Remove"))
                    }
                }
                Menu("Add sensor alert") {
                    ForEach(monitor.inventory.temperatureSensors.filter { store.settings.alerts.sensorThresholds[$0.id.rawValue] == nil }) { d in
                        Button(d.name) { store.settings.alerts.sensorThresholds[d.id.rawValue] = 90 }
                    }
                }
                .fixedSize()
            }

            Section {
                Stepper(value: $store.settings.alerts.hysteresis, in: 1...20, step: 1) {
                    Text("Hysteresis: \(ValueFormatter(unit: unit, decimals: 0, showUnit: false).number(unit.convertDelta(fromCelsius: store.settings.alerts.hysteresis), decimals: 0))\(unit.symbol)")
                }
                Stepper(value: $store.settings.alerts.minimumDuration, in: 0...300, step: 5) {
                    Text("Minimum duration above the limit: \(Int(store.settings.alerts.minimumDuration)) s")
                }
                Stepper(value: $store.settings.alerts.renotifyMinutes, in: 1...120, step: 1) {
                    Text("Minimum interval between notifications: \(Int(store.settings.alerts.renotifyMinutes)) min")
                }
            } header: {
                Text("Repetition control")
            } footer: {
                Text("An alert starts after the value stays above the limit for the minimum duration, and ends only when it drops below the limit minus the hysteresis.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { alerts.refreshAuthorization() }
    }

    private func isAvailable(_ m: Metric) -> Bool {
        MetricResolver.sensorID(for: m, inventory: monitor.inventory) != nil
    }

    private func thresholdRow(_ m: Metric) -> some View {
        let key = m.key
        let enabled = Binding(get: { store.settings.alerts.enabledMetrics.contains(key) }, set: { on in
            if on { store.settings.alerts.enabledMetrics.insert(key) } else { store.settings.alerts.enabledMetrics.remove(key) }
        })
        let threshold = Binding(get: { store.settings.alerts.threshold(for: m) ?? 90 },
                                set: { store.settings.alerts.thresholds[key] = $0 })
        let suggested = AlertSettings.suggestedThresholds[key]
        return HStack {
            Toggle(isOn: enabled) { Text(MetricText.title(m, inventory: monitor.inventory)) }
                .toggleStyle(.checkbox)
            Spacer()
            temperatureField(threshold)
            if let suggested, threshold.wrappedValue != suggested {
                Button("Suggested") { threshold.wrappedValue = suggested }
                    .controlSize(.small)
                    .help(Text("Restore the suggested value (\(ValueFormatter(unit: unit).temperature(suggested)))"))
            }
        }
    }

    /// Campo de limite na unidade de apresentação (guardado em °C).
    private func temperatureField(_ celsius: Binding<Double>) -> some View {
        let display = Binding<Double>(
            get: { (unit.convert(fromCelsius: celsius.wrappedValue)).rounded() },
            set: { celsius.wrappedValue = unit.toCelsius($0) })
        return HStack(spacing: 4) {
            TextField("", value: display, format: .number.precision(.fractionLength(0)))
                .labelsHidden()
                .frame(width: 52)
                .multilineTextAlignment(.trailing)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(Text("Limit"))
            Stepper("", value: display, in: unit == .celsius ? 20...130 : 68...266, step: 1).labelsHidden()
            Text(unit.symbol).foregroundStyle(.secondary)
        }
        .fixedSize()
    }
}
