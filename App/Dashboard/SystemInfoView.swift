import SwiftUI
import MTCore

/// Identificação do computador e capacidades de monitorização.
struct SystemInfoView: View {
    @EnvironmentObject private var monitor: MonitorStore

    var body: some View {
        let p = monitor.profile
        let inv = monitor.inventory
        Form {
            Section("Computer") {
                LabeledContent("Model", value: p.modelName)
                LabeledContent("Model identifier", value: p.modelIdentifier)
                LabeledContent("Processor", value: p.chipName)
                LabeledContent("Architecture", value: p.architecture.localizedName)
                if let pc = p.performanceCores, let ec = p.efficiencyCores {
                    LabeledContent("CPU cores", value: String(localized: "\(p.physicalCores) (\(pc) performance + \(ec) efficiency)"))
                } else {
                    LabeledContent("CPU cores", value: String(localized: "\(p.physicalCores) physical, \(p.logicalCores) logical"))
                }
                LabeledContent("Memory", value: p.memoryDescription)
                LabeledContent("macOS", value: "\(p.osVersion) (\(p.osBuild))")
                LabeledContent("App architecture", value: p.processArchitecture + (p.isTranslated ? " (Rosetta 2)" : ""))
                LabeledContent("Battery", value: p.hasBattery ? String(localized: "Installed") : String(localized: "Not installed"))
            }
            Section("Monitoring capabilities") {
                LabeledContent("Temperature sensors",
                               value: "\(inv.sensors.filter { $0.kind == .temperature && $0.aggregation == .measured }.count)")
                LabeledContent("Calculated values",
                               value: "\(inv.sensors.filter { $0.aggregation != .measured }.count)")
                LabeledContent("Fans", value: fanText(inv))
                LabeledContent("Thermal state (macOS)", value: monitor.snapshot.thermalPressure.localizedName)
                ForEach(inv.providers) { ps in
                    LabeledContent {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(ps.health.localizedName).foregroundStyle(ps.health == .active ? .green : .secondary)
                            Text(ps.detail).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                        }
                    } label: {
                        Text(ps.name)
                    }
                }
            }
            Section("Sensors by category") {
                let measured = inv.sensors.filter { $0.kind == .temperature && $0.aggregation == .measured }
                let byCat = Dictionary(grouping: measured, by: \.category)
                ForEach(byCat.keys.sorted(), id: \.self) { c in
                    LabeledContent(c.localizedName, value: "\(byCat[c]!.count)")
                }
            }
            Section("Compatibility") {
                Text(compatibilityText(p))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .textSelection(.enabled)
    }

    private func fanText(_ inv: SensorInventory) -> String {
        switch inv.fanAvailability {
        case .present: return "\(inv.fans.count)"
        case .noFans: return String(localized: "None (passive cooling)")
        case .unknown: return String(localized: "Unknown")
        }
    }

    private func compatibilityText(_ p: HardwareProfile) -> String {
        if p.appleSiliconChip == AppleSiliconChip(generation: 4, variant: .pro) {
            return String(localized: "This model (Apple M4 Pro) was physically tested during development. CPU and GPU sensors were validated with load tests.")
        }
        switch p.architecture {
        case .appleSilicon:
            if let chip = p.appleSiliconChip, chip.generation <= 5 {
                return String(localized: "Sensors for this chip generation come from a reference catalog and were not physically validated on this exact model. Values are real readings; the identification of some sensors may be approximate.")
            }
            return String(localized: "This chip generation is not yet in the sensor catalog. Only sensors named by macOS and common keys are identified; you can show unidentified sensors in Settings › Sensors.")
        case .intel:
            return String(localized: "Intel Macs are supported through the SMC sensor catalog, but this version was not physically tested on Intel hardware.")
        case .unknown:
            return String(localized: "Unknown architecture.")
        }
    }
}
