import SwiftUI
import MTCore

struct MenuBarSettingsView: View {
    @EnvironmentObject private var store: SettingsStore
    @EnvironmentObject private var monitor: MonitorStore
    @Environment(\.colorScheme) private var colorScheme

    private var mb: Binding<MenuBarSettings> { $store.settings.menuBar }

    var body: some View {
        Form {
            Section("Preview") {
                preview
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 6)
            }
            Section {
                List {
                    ForEach(mb.items) { $item in
                        HStack {
                            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                            Toggle(isOn: $item.enabled) {
                                HStack {
                                    Image(systemName: MetricText.symbol(item.metric)).frame(width: 18)
                                    Text(MetricText.title(item.metric, inventory: monitor.inventory))
                                    if !isAvailable(item.metric) {
                                        Text("Not available on this Mac").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .toggleStyle(.checkbox)
                            Spacer()
                            if case .sensor = item.metric {
                                Button {
                                    store.settings.menuBar.items.removeAll { $0.id == item.id }
                                } label: { Image(systemName: "minus.circle") }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel(Text("Remove"))
                            }
                        }
                        .padding(.vertical, 1)
                    }
                    .onMove { store.settings.menuBar.items.move(fromOffsets: $0, toOffset: $1) }
                }
                .frame(minHeight: 260)
                HStack {
                    Menu("Add sensor") {
                        ForEach(addableSensors) { d in
                            Button(d.name) {
                                store.settings.menuBar.items.append(MenuBarItem(metric: .sensor(d.id), enabled: true))
                            }
                        }
                    }
                    .fixedSize()
                    Spacer()
                    Text("Drag items to change their order.").font(.caption).foregroundStyle(.secondary)
                }
            } header: {
                Text("Indicators")
            }
            Section("Format") {
                Picker("Style", selection: mb.style) {
                    Text("Detailed (single line)").tag(MenuBarStyle.detailed)
                    Text("Compact (name above value)").tag(MenuBarStyle.compact)
                }
                Toggle("Show only the app icon", isOn: mb.iconOnly)
                Group {
                    Toggle("Show app icon", isOn: mb.showAppIcon)
                    Toggle("Show names", isOn: mb.showNames)
                    Toggle("Show icons", isOn: mb.showIcons)
                    Toggle("Show units", isOn: mb.showUnits)
                    Toggle("Show separators", isOn: mb.separator)
                    Toggle("Indicative colors (warning/limit)", isOn: mb.useColors)
                    Picker("Decimal places", selection: mb.decimals) {
                        Text("0").tag(0)
                        Text("1").tag(1)
                        Text("2").tag(2)
                    }
                    Stepper(value: mb.maxVisible, in: 1...8) {
                        Text("Maximum visible indicators: \(store.settings.menuBar.maxVisible)")
                    }
                }
                .disabled(store.settings.menuBar.iconOnly)
            }
            Section {
                EmptyView()
            } footer: {
                Text("On MacBooks with a notch, menu bar space is limited: the compact style and fewer indicators help keep them visible. Colors use the alert limits configured in the Alerts tab.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func isAvailable(_ m: Metric) -> Bool {
        if case .thermalState = m { return true }
        return MetricResolver.sensorID(for: m, inventory: monitor.inventory) != nil
    }

    private var addableSensors: [SensorDescriptor] {
        let used = Set(store.settings.menuBar.items.compactMap { item -> SensorID? in
            if case .sensor(let id) = item.metric { return id }
            return nil
        })
        return monitor.inventory.sensors.filter { $0.kind == .temperature && !used.contains($0.id) }
    }

    /// Pré-visualização real (mesmo renderizador da barra de menus).
    private var preview: some View {
        let s = store.settings
        let segments = s.menuBar.iconOnly ? [] : previewSegments(s)
        let appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)!
        let image = MenuBarRenderer.render(segments: segments, style: s.menuBar.style,
                                           showAppIcon: s.menuBar.showAppIcon || s.menuBar.iconOnly,
                                           separator: s.menuBar.separator, colored: s.menuBar.useColors,
                                           appearance: appearance, height: 24)
        return Image(nsImage: image)
            .renderingMode(image.isTemplate ? .template : .original)
            .foregroundStyle(.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 2)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
            .accessibilityLabel(Text("Menu bar preview"))
    }

    private func previewSegments(_ s: AppSettings) -> [MenuBarSegment] {
        let mb = s.menuBar
        let fmt = ValueFormatter(unit: s.temperatureUnit, decimals: mb.decimals, showUnit: mb.showUnits)
        var out: [MenuBarSegment] = []
        for item in mb.items where item.enabled {
            if out.count >= mb.maxVisible { break }
            let name = mb.showNames ? MetricText.short(item.metric, inventory: monitor.inventory) : nil
            let symbol = mb.showIcons ? MetricText.symbol(item.metric) : nil
            if case .thermalState = item.metric {
                let p = monitor.snapshot.thermalPressure
                out.append(MenuBarSegment(symbol: symbol, name: name, value: p.localizedName, widthTemplate: p.localizedName,
                                          level: ThermalLevel.forPressure(p), accessibility: ""))
                continue
            }
            guard let id = MetricResolver.sensorID(for: item.metric, inventory: monitor.inventory),
                  let d = monitor.descriptor(id) else { continue }
            let v = monitor.snapshot.value(id)
            let text = d.kind == .fanSpeed ? fmt.rpm(v) : fmt.temperature(v)
            let level = d.kind == .fanSpeed ? ThermalLevel.normal
                : ThermalLevel.forTemperature(v, threshold: s.alerts.threshold(for: item.metric))
            out.append(MenuBarSegment(symbol: symbol, name: name, value: text, widthTemplate: text, level: level, accessibility: ""))
        }
        return out
    }
}
