import SwiftUI
import MTCore

/// Painel de acesso rápido (ao clicar no ícone da barra de menus).
struct PopoverView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var monitor: MonitorStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var alerts: AlertCoordinator

    private var settings: AppSettings { settingsStore.settings }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if !alerts.activeAlerts.isEmpty { alertBanner }
            tiles
            fans
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 360)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(monitor.profile.modelName).font(.headline)
                Text(monitor.profile.chipName).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            ThermalStateBadge(pressure: monitor.snapshot.thermalPressure, compact: true)
        }
    }

    private var alertBanner: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(alerts.activeAlerts) { a in
                Label {
                    Text("\(a.title): \(settings.formatter.temperature(a.value)) (limit \(settings.formatter.temperature(a.threshold)))")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .font(.callout)
                .foregroundStyle(.red)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }

    private var tiles: some View {
        let metrics: [Metric] = [.cpu, .gpu, .soc, .ssd, .memory, .battery, .neuralEngine]
            .filter { MetricResolver.sensorID(for: $0, inventory: monitor.inventory) != nil }
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(metrics, id: \.self) { m in
                PopoverTile(metric: m)
            }
        }
        .overlay {
            if metrics.isEmpty {
                Text(monitor.hasData ? "No temperature sensors available on this Mac." : "Reading sensors…")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var fans: some View {
        switch monitor.inventory.fanAvailability {
        case .noFans:
            Label("No fans — passive cooling", systemImage: "fan")
                .font(.callout).foregroundStyle(.secondary)
        case .unknown:
            if monitor.hasData {
                Label("Fan information unavailable", systemImage: "fan")
                    .font(.callout).foregroundStyle(.secondary)
            }
        case .present:
            VStack(spacing: 6) {
                ForEach(monitor.inventory.fans) { fan in
                    let r = monitor.snapshot.fans.first { $0.index == fan.index }
                    HStack(spacing: 8) {
                        Image(systemName: "fan").foregroundStyle(.secondary)
                        Text(fan.name).font(.callout)
                        Spacer()
                        if let r, let pct = r.percentOfMaximum {
                            LevelBar(fraction: pct / 100).frame(width: 70)
                        }
                        Text(fanText(r)).font(.callout.monospacedDigit()).frame(minWidth: 80, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func fanText(_ r: FanReading?) -> String {
        guard let r else { return "—" }
        switch r.status {
        case .running, .stopped: return ValueFormatter().rpm(r.actual)
        default: return r.status.localizedName
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if monitor.hasData {
                Text("Updated \(TimeText.time(monitor.snapshot.timestamp))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                coordinator.showMainWindow()
            } label: {
                Image(systemName: "macwindow")
            }
            .help("Open main window")
            .accessibilityLabel("Open main window")
            Button {
                coordinator.showSettings()
            } label: {
                Image(systemName: "gearshape")
            }
            .help("Settings")
            .accessibilityLabel("Settings")
            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
            }
            .help("Quit MacThermal Monitor")
            .accessibilityLabel("Quit MacThermal Monitor")
        }
        .buttonStyle(.borderless)
        .controlSize(.large)
    }
}

/// Mosaico de um indicador com mini-gráfico (últimos 5 minutos).
struct PopoverTile: View {
    var metric: Metric
    @EnvironmentObject private var monitor: MonitorStore
    @EnvironmentObject private var settingsStore: SettingsStore

    var body: some View {
        let settings = settingsStore.settings
        let id = MetricResolver.sensorID(for: metric, inventory: monitor.inventory)
        let value = id.flatMap { monitor.snapshot.value($0) }
        let level = ThermalLevel.forTemperature(value, threshold: settings.alerts.threshold(for: metric))
        let unit = settings.temperatureUnit
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: MetricText.symbol(metric)).foregroundStyle(.secondary)
                Text(MetricText.short(metric, inventory: monitor.inventory)).font(.caption.weight(.semibold))
                Spacer()
                if let id, let d = monitor.descriptor(id) { AggregationBadge(aggregation: d.aggregation) }
            }
            ValueText(text: settings.formatter.temperature(value), size: 22,
                      color: id.flatMap { monitor.snapshot.readings[$0]?.status } == .stale ? .secondary
                          : (settings.menuBar.useColors ? level.color : .primary))
            if let id { ReadingNote(reading: monitor.snapshot.readings[id], compact: true) }
            Group {
                if let id {
                    ThrottledSparkline(id: id, range: 300, maxPoints: 90, unit: unit, isTemperature: true,
                                       epoch: ThrottledSparkline.epoch(for: monitor.snapshot.timestamp, every: 4),
                                       colorValue: value, history: monitor.history)
                        .equatable()
                }
            }
            .frame(height: 24)
        }
        .padding(10)
        .card(cornerRadius: 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(MetricText.title(metric)): \(settings.formatter.temperature(value))"))
    }
}
