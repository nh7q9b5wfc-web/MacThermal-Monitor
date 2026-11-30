import SwiftUI
import Charts
import MTCore
import MTHistory

struct FansView: View {
    @EnvironmentObject private var monitor: MonitorStore
    @State private var range: HistoryRange = .fifteenMinutes

    var body: some View {
        switch monitor.inventory.fanAvailability {
        case .noFans:
            EmptyStateView(symbol: "fan", title: "This Mac has no fans",
                           message: "This computer uses passive cooling. Temperatures are still monitored normally.")
        case .unknown:
            if monitor.hasData {
                EmptyStateView(symbol: "fan", title: "Fan information unavailable",
                               message: "The System Management Controller did not report the number of fans. See System information for details.")
            } else {
                ProgressView("Reading sensors…")
            }
        case .present:
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Fan speed is controlled exclusively by macOS. MacThermal Monitor only reads it.")
                            .font(.callout).foregroundStyle(.secondary)
                        Spacer()
                        Picker("Period", selection: $range) {
                            ForEach([HistoryRange.fiveMinutes, .fifteenMinutes, .oneHour, .sixHours, .twentyFourHours]) {
                                Text($0.localizedName).tag($0)
                            }
                        }
                        .frame(width: 220)
                    }
                    ForEach(monitor.inventory.fans) { fan in FanCard(fan: fan, range: range) }
                }
                .padding(20)
            }
        }
    }
}

struct FanCard: View {
    var fan: FanDescriptor
    var range: HistoryRange
    @EnvironmentObject private var monitor: MonitorStore

    var body: some View {
        let r = monitor.snapshot.fans.first { $0.index == fan.index }
        let stats = monitor.history.statistics(fan.id)
        let fmt = ValueFormatter()
        let history = monitor.history.series(fan.id, range: range.seconds, maxPoints: 300)
        let points = ChartData.points(history, series: fan.name)

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Label(fan.name, systemImage: "fan").font(.title3.weight(.semibold))
                    if let t = fan.technicalName { Text(t).font(.caption).foregroundStyle(.secondary) }
                    Text(r?.status.localizedName ?? "—").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    ValueText(text: fmt.rpm(r?.actual), size: 34)
                    if let pct = r?.percentOfMaximum {
                        Text("\(Int(pct.rounded()))% of maximum").foregroundStyle(.secondary)
                    }
                }
            }
            if let pct = r?.percentOfMaximum {
                LevelBar(fraction: pct / 100).frame(height: 8)
            }
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 6) {
                GridRow {
                    info("Minimum (SMC)", fmt.rpm(r?.minimum))
                    info("Maximum (SMC)", fmt.rpm(r?.maximum))
                    info("Target", fmt.rpm(r?.target))
                    info("Mode", modeText(r?.mode))
                }
                GridRow {
                    info("Lowest recorded", fmt.rpm(stats?.minimum))
                    info("Highest recorded", fmt.rpm(stats?.maximum))
                    info("Average", fmt.rpm(stats?.average))
                    info("Samples", stats.map { "\($0.count)" } ?? "—")
                }
            }
            if points.count > 1 {
                Chart(points) { p in
                    LineMark(x: .value("Time", p.date), y: .value("RPM", p.value), series: .value("Segment", "\(p.segment)"))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(Color.accentColor)
                    AreaMark(x: .value("Time", p.date), y: .value("RPM", p.value), series: .value("Segment", "\(p.segment)"))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(Color.accentColor.opacity(0.1))
                }
                .chartYAxisLabel("RPM")
                .chartYScale(domain: 0...max(r?.maximum ?? 0, points.map(\.value).max() ?? 0, 100))
                .frame(height: 180)
                .accessibilityLabel(Text("Fan speed history"))
            } else {
                Text("Collecting history…").font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .card()
    }

    private func modeText(_ mode: Int?) -> String {
        guard let mode else { return "—" }
        switch mode {
        case 0: return String(localized: "Automatic (macOS)")
        case 3: return String(localized: "System")
        default: return String(localized: "Other (\(mode))")
        }
    }

    private func info(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.callout.monospacedDigit())
        }
        .accessibilityElement(children: .combine)
    }
}
