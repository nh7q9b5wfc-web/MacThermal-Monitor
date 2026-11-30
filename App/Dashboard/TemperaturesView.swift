import SwiftUI
import MTCore

/// Lista completa de sensores, organizados por categoria.
struct TemperaturesView: View {
    @EnvironmentObject private var monitor: MonitorStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @State private var search = ""
    @State private var favoritesOnly = false

    private var settings: AppSettings { settingsStore.settings }

    var body: some View {
        let groups = grouped()
        Group {
            if monitor.inventory.temperatureSensors.isEmpty {
                if monitor.hasData {
                    EmptyStateView(symbol: "thermometer.medium", title: "No temperature sensors available",
                                   message: "MacThermal Monitor could not find accessible temperature sensors on this Mac. See System information for details.")
                } else {
                    ProgressView("Reading sensors…")
                }
            } else {
                List {
                    ForEach(groups, id: \.0) { category, sensors in
                        Section {
                            ForEach(sensors) { d in SensorRow(descriptor: d) }
                        } header: {
                            Label(category.localizedName, systemImage: category.symbolName)
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .searchable(text: $search, prompt: Text("Search sensors"))
        .toolbar {
            ToolbarItemGroup {
                Toggle(isOn: $favoritesOnly) {
                    Label("Favorites only", systemImage: favoritesOnly ? "star.fill" : "star")
                }
                .help("Show only favorite sensors")
                Button {
                    monitor.history.resetStatistics()
                    monitor.objectWillChange.send()
                } label: {
                    Label("Reset statistics", systemImage: "arrow.counterclockwise")
                }
                .help("Reset minimum, maximum and average values")
            }
        }
    }

    private func grouped() -> [(SensorCategory, [SensorDescriptor])] {
        var sensors = monitor.inventory.sensors.filter { $0.kind == .temperature }
        if !settings.showUnavailableSensors {
            sensors = sensors.filter { d in
                guard let r = monitor.snapshot.readings[d.id] else { return !monitor.hasData }
                return r.status.hasUsableValue
            }
        }
        if favoritesOnly { sensors = sensors.filter { settings.favoriteSensors.contains($0.id) } }
        let q = search.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            sensors = sensors.filter {
                $0.name.localizedCaseInsensitiveContains(q) || $0.technicalKey.localizedCaseInsensitiveContains(q)
                    || $0.category.localizedName.localizedCaseInsensitiveContains(q)
            }
        }
        let dict = Dictionary(grouping: sensors, by: \.category)
        return dict.keys.sorted().map { ($0, dict[$0]!) }
    }
}

struct SensorRow: View {
    var descriptor: SensorDescriptor
    @EnvironmentObject private var monitor: MonitorStore
    @EnvironmentObject private var settingsStore: SettingsStore

    var body: some View {
        let s = settingsStore.settings
        let d = descriptor
        let r = monitor.snapshot.readings[d.id]
        let stats = monitor.history.statistics(d.id)
        let f = s.preciseFormatter
        let duplicateOf = monitor.snapshot.duplicates[d.id]
        let isFavorite = s.favoriteSensors.contains(d.id)

        HStack(spacing: 12) {
            Button {
                toggleFavorite()
            } label: {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .foregroundStyle(isFavorite ? Color.yellow : Color.secondary)
            }
            .buttonStyle(.borderless)
            .help(isFavorite ? "Remove from favorites" : "Add to favorites")
            .accessibilityLabel(isFavorite ? Text("Remove from favorites") : Text("Add to favorites"))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(d.name).help(d.note ?? d.technicalKey)
                    AggregationBadge(aggregation: d.aggregation)
                    if let dup = duplicateOf {
                        Text("Duplicate of \(monitor.descriptor(dup)?.technicalKey ?? dup.rawValue)")
                            .font(.caption2).foregroundStyle(.secondary)
                            .help("This sensor reports exactly the same values as another sensor and is excluded from averages.")
                    }
                }
                HStack(spacing: 6) {
                    if s.showTechnicalIDs {
                        Text(technicalLabel(d)).font(.caption.monospaced()).foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    if d.confidence != .validated && d.confidence != .catalog && d.confidence != .systemNamed || s.showTechnicalIDs {
                        Text(d.confidence.localizedName).font(.caption2).foregroundStyle(.tertiary)
                    }
                    if let r { StatusBadge(status: r.status) }
                }
            }
            Spacer()
            ThrottledSparkline(id: d.id, range: 300, maxPoints: 60, unit: s.temperatureUnit, isTemperature: true,
                               epoch: ThrottledSparkline.epoch(for: monitor.snapshot.timestamp),
                               colorValue: r?.usableValue, history: monitor.history)
                .equatable()
                .frame(width: 90, height: 22)
            statColumn(String(localized: "Min"), f.temperature(stats?.minimum))
            statColumn(String(localized: "Avg"), f.temperature(stats?.average))
            statColumn(String(localized: "Max"), f.temperature(stats?.maximum))
            Text(f.temperature(r?.usableValue))
                .font(.body.monospacedDigit().weight(.semibold))
                .frame(width: 78, alignment: .trailing)
                .foregroundStyle(r?.status == .stale ? .secondary : .primary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .contextMenu {
            Button(isFavorite ? "Remove from favorites" : "Add to favorites") { toggleFavorite() }
            Button("Copy technical identifier") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(d.technicalKey, forType: .string)
            }
        }
    }

    private func technicalLabel(_ d: SensorDescriptor) -> String {
        var parts = ["\(d.source.rawValue.uppercased()) \(d.technicalKey)"]
        if let t = d.dataType { parts.append(t.trimmingCharacters(in: .whitespaces)) }
        return parts.joined(separator: " · ")
    }

    private func statColumn(_ label: String, _ value: String) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.caption.monospacedDigit())
        }
        .frame(width: 62, alignment: .trailing)
    }

    private func toggleFavorite() {
        var favs = settingsStore.settings.favoriteSensors
        if let i = favs.firstIndex(of: descriptor.id) { favs.remove(at: i) } else { favs.append(descriptor.id) }
        settingsStore.settings.favoriteSensors = favs
    }
}
