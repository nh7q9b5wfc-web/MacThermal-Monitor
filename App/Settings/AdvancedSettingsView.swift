import SwiftUI
import MTCore

struct AdvancedSettingsView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var store: SettingsStore
    @EnvironmentObject private var monitor: MonitorStore
    @State private var confirmReset = false
    @State private var showRejected = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Toggle("Show technical identifiers", isOn: $store.settings.showTechnicalIDs)
                Spacer()
                Button("Rescan sensors") { coordinator.monitor.rediscover() }
                Button("Export diagnostic report…") { coordinator.exportDiagnostics() }
                Button("Reset settings…", role: .destructive) { confirmReset = true }
            }
            Text("Technical information of the sensors")
                .font(.headline)
            DiagnosticsTable()
                .frame(minHeight: 220)
            DisclosureGroup(isExpanded: $showRejected) {
                if monitor.inventory.rejected.isEmpty {
                    Text("No sensors were rejected.").foregroundStyle(.secondary)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(monitor.inventory.rejected) { r in
                                Text("\(r.source.rawValue.uppercased()) \(r.technicalKey) — \(r.reason) [\(r.rawValue ?? "—")]")
                                    .font(.caption.monospaced())
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    .frame(maxHeight: 100)
                }
            } label: {
                Text("Rejected sensors (\(monitor.inventory.rejected.count))")
            }
            GroupBox("Compatibility and safety") {
                Text("MacThermal Monitor only reads sensors. It never writes to the SMC, never changes fan speeds, thermal limits or power settings, and needs no administrator privileges. It reads the SMC and IOHID through undocumented Apple interfaces that are isolated and verified at runtime: if a future macOS update changes them, the affected sensors are shown as unavailable instead of crashing the app.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(8)
        .confirmationDialog("Reset all settings to their defaults?", isPresented: $confirmReset) {
            Button("Reset settings", role: .destructive) {
                store.resetToDefaults()
                coordinator.alerts.reset()
            }
        } message: {
            Text("Menu bar indicators, alerts, favorites and all other preferences will be restored. History is not affected.")
        }
    }
}

/// Tabela técnica de sensores (diagnóstico de hardware).
struct DiagnosticsTable: View {
    @EnvironmentObject private var monitor: MonitorStore
    @State private var sortOrder = [KeyPathComparator(\Row.category)]

    struct Row: Identifiable {
        var id: String
        var name: String
        var category: String
        var source: String
        var key: String
        var type: String
        var confidence: String
        var status: String
        var value: String
    }

    var body: some View {
        let rows = makeRows().sorted(using: sortOrder)
        Table(rows, sortOrder: $sortOrder) {
            TableColumn("Sensor", value: \.name)
            TableColumn("Category", value: \.category)
            TableColumn("Source", value: \.source).width(50)
            TableColumn("Key", value: \.key)
            TableColumn("Type", value: \.type).width(44)
            TableColumn("Identification", value: \.confidence)
            TableColumn("Status", value: \.status)
            TableColumn("Value", value: \.value).width(70)
        }
        .font(.callout.monospacedDigit())
    }

    private func makeRows() -> [Row] {
        monitor.inventory.sensors.map { d in
            let r = monitor.snapshot.readings[d.id]
            let v: String
            if let x = r?.value { v = d.kind == .fanSpeed ? String(format: "%.0f RPM", x) : String(format: "%.2f °C", x) } else { v = "—" }
            return Row(id: d.id.rawValue, name: d.name, category: d.category.localizedName, source: d.source.rawValue.uppercased(),
                       key: d.technicalKey, type: d.dataType ?? "—", confidence: d.confidence.localizedName,
                       status: r?.status.localizedName ?? "—", value: v)
        }
    }
}
