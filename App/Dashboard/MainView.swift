import SwiftUI
import MTCore

struct MainView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var monitor: MonitorStore

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { coordinator.selectedSection },
                                    set: { if let s = $0 { coordinator.selectedSection = s } })) {
                Section {
                    ForEach([MainSection.overview, .temperatures, .fans, .history], id: \.self) { s in
                        Label(s.title, systemImage: s.symbol).tag(s)
                    }
                }
                Section {
                    ForEach([MainSection.system, .settings], id: \.self) { s in
                        Label(s.title, systemImage: s.symbol).tag(s)
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(Text(coordinator.selectedSection.title))
    }

    @ViewBuilder
    private var detail: some View {
        switch coordinator.selectedSection {
        case .overview: OverviewView()
        case .temperatures: TemperaturesView()
        case .fans: FansView()
        case .history: HistoryView()
        case .system: SystemInfoView()
        case .settings: SettingsView(embedded: true)
        }
    }
}

// MARK: - Visão geral

struct OverviewView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var monitor: MonitorStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var alerts: AlertCoordinator

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if !alerts.activeAlerts.isEmpty { alertList }
                if !monitor.hasData {
                    ProgressView("Reading sensors…").frame(maxWidth: .infinity).padding(40)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 420), spacing: 14)], spacing: 14) {
                        ForEach(cards, id: \.self) { m in OverviewCard(metric: m) }
                        FanSummaryCard()
                        ThermalStateCard()
                    }
                }
                footnote
            }
            .padding(20)
        }
    }

    private var cards: [Metric] {
        [.cpu, .gpu, .soc, .memory, .ssd, .battery, .neuralEngine]
            .filter { MetricResolver.sensorID(for: $0, inventory: monitor.inventory) != nil }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 52, height: 52)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(monitor.profile.modelName).font(.title2.weight(.semibold))
                Text("\(monitor.profile.chipName) · \(monitor.profile.memoryDescription) · macOS \(monitor.profile.osVersion)")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                ThermalStateBadge(pressure: monitor.snapshot.thermalPressure)
                if monitor.hasData {
                    Text("Updated \(TimeText.time(monitor.snapshot.timestamp))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var alertList: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(alerts.activeAlerts) { a in
                let f = settingsStore.settings.formatter
                Label {
                    Text("\(a.title) is at \(f.temperature(a.value)) — above the configured limit of \(f.temperature(a.threshold)) since \(TimeText.time(a.since)).")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }

    private var footnote: some View {
        Text("Values marked “Average” or “Maximum” are calculated by MacThermal Monitor from the individual sensors. The thermal state is reported by macOS and is not a temperature measurement.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct OverviewCard: View {
    var metric: Metric
    @EnvironmentObject private var monitor: MonitorStore
    @EnvironmentObject private var settingsStore: SettingsStore

    var body: some View {
        let s = settingsStore.settings
        let inv = monitor.inventory
        let id = MetricResolver.sensorID(for: metric, inventory: inv)
        let d = id.flatMap { inv.descriptor($0) }
        let value = id.flatMap { monitor.snapshot.value($0) }
        let level = ThermalLevel.forTemperature(value, threshold: s.alerts.threshold(for: metric))
        let secondary = secondaryLines(s: s)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(MetricText.title(metric), systemImage: MetricText.symbol(metric))
                    .font(.headline)
                Spacer()
                if let d { AggregationBadge(aggregation: d.aggregation) }
            }
            HStack(alignment: .firstTextBaseline) {
                ValueText(text: s.formatter.temperature(value), size: 34,
                          color: id.flatMap { monitor.snapshot.readings[$0]?.status } == .stale ? .secondary
                              : (level == .normal ? .primary : level.color))
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    ForEach(secondary, id: \.0) { line in
                        HStack(spacing: 4) {
                            Text(line.0).foregroundStyle(.secondary)
                            Text(line.1).monospacedDigit()
                        }.font(.caption)
                    }
                }
            }
            if let id { ReadingNote(reading: monitor.snapshot.readings[id]) }
            Group {
                if let id {
                    ThrottledSparkline(id: id, range: 600, maxPoints: 120, unit: s.temperatureUnit, isTemperature: true,
                                       epoch: ThrottledSparkline.epoch(for: monitor.snapshot.timestamp),
                                       colorValue: value, history: monitor.history)
                        .equatable()
                }
            }
            .frame(height: 44)
            if let id, let st = monitor.history.statistics(id) {
                HStack {
                    Text("Min \(s.formatter.temperature(st.minimum))")
                    Spacer()
                    Text("Avg \(s.formatter.temperature(st.average))")
                    Spacer()
                    Text("Max \(s.formatter.temperature(st.maximum))")
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .card()
        .accessibilityElement(children: .combine)
    }

    /// Valores complementares (ex.: máximo da CPU, médias P/E).
    private func secondaryLines(s: AppSettings) -> [(String, String)] {
        let inv = monitor.inventory
        let snap = monitor.snapshot
        func line(_ label: String, _ id: SensorID) -> (String, String)? {
            guard inv.descriptor(id) != nil else { return nil }
            return (label, s.formatter.temperature(snap.value(id)))
        }
        switch metric {
        case .cpu:
            return [line(String(localized: "Maximum"), .derived(.cpu, .maximum)),
                    line(String(localized: "P-cores"), .derived(.cpuPerformance, .average)),
                    line(String(localized: "E-cores"), .derived(.cpuEfficiency, .average))].compactMap { $0 }
        case .gpu: return [line(String(localized: "Maximum"), .derived(.gpu, .maximum))].compactMap { $0 }
        case .soc: return [line(String(localized: "Maximum"), .derived(.soc, .maximum))].compactMap { $0 }
        case .memory: return [line(String(localized: "Maximum"), .derived(.memory, .maximum))].compactMap { $0 }
        default: return []
        }
    }
}

struct FanSummaryCard: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var monitor: MonitorStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Fans", systemImage: "fan").font(.headline)
            switch monitor.inventory.fanAvailability {
            case .noFans:
                Text("This Mac has no fans (passive cooling).").foregroundStyle(.secondary)
            case .unknown:
                Text("Fan information is not available.").foregroundStyle(.secondary)
            case .present:
                ForEach(monitor.inventory.fans) { fan in
                    let r = monitor.snapshot.fans.first { $0.index == fan.index }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(fan.name)
                            Spacer()
                            ValueText(text: ValueFormatter().rpm(r?.actual), size: 20)
                        }
                        if let pct = r?.percentOfMaximum {
                            LevelBar(fraction: pct / 100)
                            Text("\(Int(pct.rounded()))% of maximum · \(r?.status.localizedName ?? "")")
                                .font(.caption).foregroundStyle(.secondary)
                        } else if let r {
                            Text(r.status.localizedName).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
        .onTapGesture { coordinator.selectedSection = .fans }
    }
}

struct ThermalStateCard: View {
    @EnvironmentObject private var monitor: MonitorStore

    var body: some View {
        let p = monitor.snapshot.thermalPressure
        VStack(alignment: .leading, spacing: 10) {
            Label("macOS thermal state", systemImage: "gauge.medium").font(.headline)
            HStack(spacing: 6) {
                ForEach(ThermalPressure.allCases, id: \.self) { s in
                    Capsule()
                        .fill(s <= p ? s.color : Color.secondary.opacity(0.2))
                        .frame(height: 8)
                }
            }
            .accessibilityHidden(true)
            ThermalStateBadge(pressure: p)
            Text(p.localizedDescription).font(.callout).foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }
}
