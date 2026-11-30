import SwiftUI
import MTCore
import MTHistory

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, sensors, menuBar, alerts, history, advanced
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .general: return "General"
        case .sensors: return "Sensors"
        case .menuBar: return "Menu Bar"
        case .alerts: return "Alerts"
        case .history: return "History"
        case .advanced: return "Advanced"
        }
    }
    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .sensors: return "thermometer.medium"
        case .menuBar: return "menubar.rectangle"
        case .alerts: return "bell.badge"
        case .history: return "chart.xyaxis.line"
        case .advanced: return "wrench.and.screwdriver"
        }
    }
}

struct SettingsView: View {
    var embedded = false
    @EnvironmentObject private var coordinator: AppCoordinator

    var body: some View {
        // Controlo segmentado sempre visível (o TabView em janelas AppKit pode recolher os
        // separadores para o menu de excesso da barra de ferramentas).
        VStack(spacing: 0) {
            Picker("", selection: $coordinator.selectedSettingsTab) {
                ForEach(SettingsTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 16)
            .padding(.top, embedded ? 8 : 12)
            .padding(.bottom, 4)
            content(coordinator.selectedSettingsTab)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func content(_ tab: SettingsTab) -> some View {
        switch tab {
        case .general: GeneralSettingsView()
        case .sensors: SensorSettingsView()
        case .menuBar: MenuBarSettingsView()
        case .alerts: AlertSettingsView()
        case .history: HistorySettingsView()
        case .advanced: AdvancedSettingsView()
        }
    }
}

// MARK: - Geral

struct GeneralSettingsView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var store: SettingsStore
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var launchError: String?
    @State private var launchStatus = LaunchAtLogin.statusDescription
    @State private var languageChanged = false

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
                Text("Login item status: \(launchStatus)").font(.caption).foregroundStyle(.secondary)
                if LaunchAtLogin.requiresApproval {
                    HStack {
                        Text("Waiting for approval in System Settings › General › Login Items.")
                            .font(.caption).foregroundStyle(.orange)
                        Button("Open Login Items") { LaunchAtLogin.openSystemSettings() }
                    }
                }
                if let launchError { Text(launchError).font(.caption).foregroundStyle(.red) }
                Toggle("Show icon in the Dock", isOn: $store.settings.showDockIcon)
                Toggle("Open main window at launch", isOn: $store.settings.openMainWindowAtLaunch)
            } footer: {
                Text("MacThermal Monitor keeps running in the menu bar when its windows are closed. Use Quit in the menu bar panel to stop it completely.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Appearance and language") {
                Picker("Appearance", selection: $store.settings.appearance) {
                    Text("Automatic (system)").tag(AppearanceMode.system)
                    Text("Light").tag(AppearanceMode.light)
                    Text("Dark").tag(AppearanceMode.dark)
                }
                Picker("Language", selection: Binding(get: { store.settings.language }, set: { lang in
                    coordinator.setLanguage(lang)
                    languageChanged = true
                })) {
                    Text("System language").tag(AppLanguage.system)
                    Text("Português (Portugal)").tag(AppLanguage.portuguese)
                    Text("English").tag(AppLanguage.english)
                }
                if languageChanged {
                    HStack {
                        Text("The new language is applied after restarting the app.").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Restart now") { coordinator.relaunch() }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            launchAtLogin = LaunchAtLogin.isEnabled
            launchStatus = LaunchAtLogin.statusDescription
        }
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            try LaunchAtLogin.set(on)
            launchError = nil
            // O estado do SMAppService é atualizado de forma assíncrona: reflete já o pedido
            // e confirma o estado real logo a seguir.
            launchAtLogin = on
        } catch {
            launchError = String(localized: "Could not change the login item: \(error.localizedDescription)")
            launchAtLogin = LaunchAtLogin.isEnabled
        }
        launchStatus = LaunchAtLogin.statusDescription
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            launchAtLogin = LaunchAtLogin.isEnabled || LaunchAtLogin.requiresApproval
            launchStatus = LaunchAtLogin.statusDescription
        }
    }
}

// MARK: - Sensores

struct SensorSettingsView: View {
    @EnvironmentObject private var store: SettingsStore
    @EnvironmentObject private var monitor: MonitorStore

    var body: some View {
        Form {
            Section {
                Picker("Refresh interval", selection: $store.settings.refreshInterval) {
                    ForEach(AppSettings.refreshChoices, id: \.self) { v in
                        Text(intervalText(v)).tag(v)
                    }
                }
                Toggle("Reduce refresh rate on battery power", isOn: $store.settings.reduceOnBattery)
                if store.settings.reduceOnBattery {
                    Picker("Interval on battery", selection: $store.settings.batteryInterval) {
                        ForEach([5.0, 10, 30, 60], id: \.self) { v in Text(intervalText(v)).tag(v) }
                    }
                }
            } header: {
                Text("Data collection")
            } footer: {
                Text("A single shared collector feeds the menu bar, windows, history and alerts. On Apple Silicon, IOHID sensors (SoC die, SSD, battery) are refreshed at most every 10 seconds to save energy.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Display") {
                Picker("Temperature unit", selection: $store.settings.temperatureUnit) {
                    ForEach(TemperatureUnit.allCases) { Text($0.localizedName).tag($0) }
                }
                Toggle("Show unavailable sensors", isOn: $store.settings.showUnavailableSensors)
                Toggle("Show technical identifiers", isOn: $store.settings.showTechnicalIDs)
            }
            Section {
                Toggle("Include unidentified sensors", isOn: $store.settings.showUnidentifiedSensors)
            } header: {
                Text("Unidentified sensors")
            } footer: {
                Text("Adds SMC keys and IOHID services that are not in the sensor catalog. They are shown only with their technical identifier, are never used in averages, and their meaning has not been verified.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Favorite sensors") {
                if store.settings.favoriteSensors.isEmpty {
                    Text("Mark favorites with the star in the Temperatures section.").foregroundStyle(.secondary)
                }
                ForEach(store.settings.favoriteSensors, id: \.self) { id in
                    HStack {
                        Text(monitor.descriptor(id)?.name ?? id.rawValue)
                        Spacer()
                        Button(role: .destructive) {
                            store.settings.favoriteSensors.removeAll { $0 == id }
                        } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(Text("Remove"))
                    }
                }
                .onMove { store.settings.favoriteSensors.move(fromOffsets: $0, toOffset: $1) }
            }
        }
        .formStyle(.grouped)
    }
}

func intervalText(_ seconds: Double) -> String {
    let s = Int(seconds)
    return s == 1 ? String(localized: "1 second") : String(localized: "\(s) seconds")
}

// MARK: - Histórico

struct HistorySettingsView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var store: SettingsStore
    @EnvironmentObject private var monitor: MonitorStore
    @EnvironmentObject private var history: HistoryController
    @State private var confirmClear = false
    @State private var exportRange: HistoryRange = .oneHour

    var body: some View {
        Form {
            Section {
                Picker("History duration", selection: $store.settings.historyRetention) {
                    Text("1 hour").tag(HistoryRetention.oneHour)
                    Text("6 hours").tag(HistoryRetention.sixHours)
                    Text("24 hours").tag(HistoryRetention.twentyFourHours)
                }
                Toggle("Keep history between sessions", isOn: $store.settings.persistentHistory)
                if store.settings.persistentHistory {
                    LabeledContent("File", value: history.persistence.fileURL.path)
                        .font(.caption)
                    if let size = history.persistence.fileSize {
                        LabeledContent("File size", value: ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                    }
                    if let d = history.lastSave { LabeledContent("Last saved", value: TimeText.time(d)) }
                    if let e = history.lastError { Text(e).font(.caption).foregroundStyle(.red) }
                }
            } header: {
                Text("Storage")
            } footer: {
                Text("History is kept in fixed-size circular buffers (native resolution, 10-second and 1-minute averages), so it never grows indefinitely. Saved files contain only sensor values, stored locally on this Mac.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Export") {
                Picker("Period", selection: $exportRange) {
                    ForEach(HistoryRange.allCases) { Text($0.localizedName).tag($0) }
                }
                Button("Export all sensors to CSV…") { coordinator.exportCSV(range: exportRange) }
            }
            Section("Maintenance") {
                LabeledContent("Memory used by history",
                               value: ByteCountFormatter.string(fromByteCount: Int64(monitor.history.estimatedMemoryBytes), countStyle: .memory))
                Button("Reset statistics (minimum, maximum, average)") {
                    monitor.history.resetStatistics()
                    monitor.objectWillChange.send()
                }
                Button("Clear history…", role: .destructive) { confirmClear = true }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Clear all monitoring history?", isPresented: $confirmClear) {
            Button("Clear history", role: .destructive) {
                history.clearAll()
                monitor.objectWillChange.send()
            }
        } message: {
            Text("This removes the history in memory and the saved file. It cannot be undone.")
        }
    }
}
