import SwiftUI
import Charts
import MTCore
import MTHistory

/// Gráficos de evolução com seleção e comparação de sensores.
struct HistoryView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var monitor: MonitorStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @State private var range: HistoryRange = .fifteenMinutes
    @State private var selected: Set<SensorID> = []
    @State private var hoverDate: Date?
    @State private var initialized = false

    private var settings: AppSettings { settingsStore.settings }

    var body: some View {
        HSplitView {
            sensorPicker
                .frame(minWidth: 220, idealWidth: 250, maxWidth: 320)
            let all = loadSeries()
            VStack(alignment: .leading, spacing: 12) {
                controls
                chartArea(all)
                statsTable(all)
            }
            .padding(16)
            .frame(minWidth: 420)
        }
        .onAppear(perform: initializeSelection)
        .onChangeCompat(of: monitor.inventory.generation) { _ in initializeSelection() }
    }

    // MARK: Seleção

    private var availableSensors: [SensorDescriptor] {
        monitor.inventory.sensors.filter { d in
            guard d.kind == .temperature || d.kind == .fanSpeed else { return false }
            return settings.showUnavailableSensors || monitor.snapshot.readings[d.id]?.status.hasUsableValue ?? true
        }
    }

    private func initializeSelection() {
        guard !initialized || selected.isEmpty else {
            selected = selected.filter { monitor.inventory.descriptor($0) != nil }
            return
        }
        let defaults: [Metric] = [.cpu, .gpu, .ssd]
        selected = Set(defaults.compactMap { MetricResolver.sensorID(for: $0, inventory: monitor.inventory) })
        initialized = !selected.isEmpty
    }

    private var sensorPicker: some View {
        let grouped = Dictionary(grouping: availableSensors, by: \.category)
        return List {
            ForEach(grouped.keys.sorted(), id: \.self) { cat in
                Section(cat.localizedName) {
                    ForEach(grouped[cat]!) { d in
                        Toggle(isOn: Binding(get: { selected.contains(d.id) }, set: { on in
                            if on { selected.insert(d.id) } else { selected.remove(d.id) }
                        })) {
                            HStack(spacing: 4) {
                                Text(d.name).lineLimit(1)
                                AggregationBadge(aggregation: d.aggregation)
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                }
            }
        }
        .listStyle(.inset)
    }

    private var controls: some View {
        HStack {
            Picker("Period", selection: $range) {
                ForEach(HistoryRange.allCases.filter { $0.rawValue <= settings.historyRetention.rawValue }) {
                    Text($0.localizedName).tag($0)
                }
            }
            .frame(maxWidth: 240)
            Spacer()
            Button {
                monitor.history.resetStatistics()
                monitor.objectWillChange.send()
            } label: {
                Label("Reset statistics", systemImage: "arrow.counterclockwise")
            }
            Button {
                coordinator.exportCSV(sensors: Array(selected), range: range)
            } label: {
                Label("Export CSV…", systemImage: "square.and.arrow.up")
            }
            .disabled(selected.isEmpty)
        }
    }

    // MARK: Gráficos

    private struct SeriesData: Identifiable {
        var id: SensorID
        var descriptor: SensorDescriptor
        var points: [ChartPoint]
        var summary: (min: Double, max: Double, avg: Double)?
    }

    private func loadSeries() -> [SeriesData] {
        let unit = settings.temperatureUnit
        var out: [SeriesData] = []
        for id in selected.sorted() {
            guard let d = monitor.inventory.descriptor(id) else { continue }
            let h = monitor.history.series(id, range: range.seconds, maxPoints: 400)
            let isTemp = d.kind == .temperature
            let transform: (Double) -> Double = { v in isTemp ? unit.convert(fromCelsius: v) : v }
            var summary: (min: Double, max: Double, avg: Double)?
            if let raw = HistorySeriesProcessing.summary(h) {
                summary = (min: transform(raw.min), max: transform(raw.max), avg: transform(raw.avg))
            }
            let points = ChartData.points(h, series: d.name, transform: transform)
            out.append(SeriesData(id: id, descriptor: d, points: points, summary: summary))
        }
        return out
    }

    @ViewBuilder
    private func chartArea(_ all: [SeriesData]) -> some View {
        let temps = all.filter { $0.descriptor.kind == .temperature }
        let fans = all.filter { $0.descriptor.kind == .fanSpeed }
        if all.isEmpty {
            EmptyStateView(symbol: "chart.xyaxis.line", title: "Select sensors to compare",
                           message: "Choose one or more sensors in the list on the left.")
        } else {
            VStack(spacing: 12) {
                if !temps.isEmpty { chart(temps, unitLabel: settings.temperatureUnit.symbol, height: fans.isEmpty ? 360 : 240) }
                if !fans.isEmpty { chart(fans, unitLabel: "RPM", height: temps.isEmpty ? 360 : 160) }
            }
        }
    }

    private func chart(_ series: [SeriesData], unitLabel: String, height: CGFloat) -> some View {
        let points = Array(series.flatMap { s in s.points.map { ($0, s.descriptor.name) } }.enumerated())
        let values = points.map(\.element.0.value)
        let lo = values.min() ?? 0, hi = values.max() ?? 1
        let pad = max((hi - lo) * 0.1, 1)
        let now = Date()
        return Chart {
            ForEach(points, id: \.offset) { item in
                let (p, name) = item.element
                LineMark(x: .value("Time", p.date), y: .value(unitLabel, p.value),
                         series: .value("Series", "\(name)#\(p.segment)"))
                    .foregroundStyle(by: .value("Sensor", name))
                    .interpolationMethod(.monotone)
            }
            if let hoverDate {
                RuleMark(x: .value("Time", hoverDate))
                    .foregroundStyle(.secondary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .annotation(position: .top, alignment: .leading, spacing: 4) {
                        tooltip(series: series, at: hoverDate, unit: unitLabel)
                    }
            }
        }
        .chartXScale(domain: now.addingTimeInterval(-range.seconds)...now)
        .chartYScale(domain: (lo - pad)...(hi + pad))
        .chartYAxisLabel(unitLabel)
        .chartLegend(position: .bottom, alignment: .leading)
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let loc):
                            let origin = geo[proxy.plotAreaFrame].origin
                            hoverDate = proxy.value(atX: loc.x - origin.x, as: Date.self)
                        case .ended:
                            hoverDate = nil
                        }
                    }
            }
        }
        .frame(height: height)
        .padding(12)
        .card()
        .accessibilityLabel(Text("History chart"))
    }

    private func tooltip(series: [SeriesData], at date: Date, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(TimeText.time(date)).font(.caption.weight(.semibold))
            ForEach(series) { s in
                let nearest = s.points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
                if let n = nearest, abs(n.date.timeIntervalSince(date)) < max(range.seconds / 100, 5) {
                    Text("\(s.descriptor.name): \(format(n.value, kind: s.descriptor.kind))")
                        .font(.caption.monospacedDigit())
                } else {
                    Text("\(s.descriptor.name): no data").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
    }

    private func format(_ v: Double, kind: SensorKind) -> String {
        // Os valores já estão convertidos para a unidade de apresentação.
        kind == .fanSpeed
            ? ValueFormatter().rpm(v)
            : String(format: "%.1f", locale: .current, v) + settings.temperatureUnit.symbol
    }

    // MARK: Estatísticas

    private func statsTable(_ all: [SeriesData]) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 4) {
            GridRow {
                Text("Sensor"); Text("Minimum"); Text("Average"); Text("Maximum"); Text("Type")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            ForEach(all) { s in
                GridRow {
                    Text(s.descriptor.name).lineLimit(1)
                    Text(s.summary.map { format($0.min, kind: s.descriptor.kind) } ?? "—")
                    Text(s.summary.map { format($0.avg, kind: s.descriptor.kind) } ?? "—")
                    Text(s.summary.map { format($0.max, kind: s.descriptor.kind) } ?? "—")
                    Text(s.descriptor.aggregation.localizedName).foregroundStyle(.secondary)
                }
                .font(.callout.monospacedDigit())
            }
        }
        .padding(.horizontal, 4)
    }
}
