import Foundation
import AppKit
import MTCore

/// Relatório técnico (texto) para diagnóstico e suporte. Não contém dados pessoais
/// (sem número de série, nome de utilizador ou identificadores de hardware únicos).
enum DiagnosticsReport {
    @MainActor
    static func make(monitor: MonitorStore, settings: AppSettings, history: HistoryController) -> String {
        let p = monitor.profile
        let inv = monitor.inventory
        let snap = monitor.snapshot
        let info = Bundle.main.infoDictionary ?? [:]
        let version = "\(info["CFBundleShortVersionString"] ?? "?") (\(info["CFBundleVersion"] ?? "?"))"
        var out: [String] = []
        out.append("MacThermal Monitor — relatório técnico / technical report")
        out.append("Gerado / generated: \(ISO8601DateFormatter().string(from: Date()))")
        out.append("Versão / version: \(version)")
        out.append("")
        out.append("== Hardware ==")
        out.append("Model: \(p.modelName) [\(p.modelIdentifier)]")
        out.append("Chip: \(p.chipName) — \(p.architecture.rawValue)" + (p.appleSiliconChip.map { " (M\($0.generation) \($0.variant.rawValue))" } ?? ""))
        out.append("Cores: \(p.physicalCores) physical / \(p.logicalCores) logical; P=\(p.performanceCores.map(String.init) ?? "-") E=\(p.efficiencyCores.map(String.init) ?? "-")")
        out.append("Memory: \(p.memoryDescription)")
        out.append("macOS: \(p.osVersion) (\(p.osBuild))")
        out.append("Process: \(p.processArchitecture)\(p.isTranslated ? " (Rosetta)" : "")")
        out.append("Battery installed: \(p.hasBattery)")
        out.append("")
        out.append("== Providers ==")
        for s in inv.providers { out.append("- \(s.id): \(s.health.rawValue) — \(s.detail)") }
        out.append("Fan availability: \(inv.fanAvailability.rawValue)")
        out.append("")
        out.append("== Sensors (\(inv.sensors.count)) ==")
        out.append("id | category | source | key | type | confidence | aggregation | status | value")
        for d in inv.sensors {
            let r = snap.readings[d.id]
            let v = r?.value.map { String(format: "%.2f", $0) } ?? "-"
            out.append("\(d.id) | \(d.category.rawValue) | \(d.source.rawValue) | \(d.technicalKey) | \(d.dataType ?? "-") | \(d.confidence.rawValue) | \(d.aggregation.rawValue) | \(r?.status.rawValue ?? "-") | \(v)")
        }
        if !snap.duplicates.isEmpty {
            out.append("")
            out.append("== Duplicates ==")
            for (dup, orig) in snap.duplicates.sorted(by: { $0.key < $1.key }) { out.append("\(dup) = \(orig)") }
        }
        out.append("")
        out.append("== Rejected (\(inv.rejected.count)) ==")
        for r in inv.rejected { out.append("- \(r.source.rawValue) \(r.technicalKey): \(r.reason) [\(r.rawValue ?? "-")]") }
        out.append("")
        out.append("== Fans ==")
        for f in snap.fans {
            out.append("Fan \(f.index): actual=\(f.actual.map { String(format: "%.0f", $0) } ?? "-") min=\(f.minimum.map { String(format: "%.0f", $0) } ?? "-") max=\(f.maximum.map { String(format: "%.0f", $0) } ?? "-") target=\(f.target.map { String(format: "%.0f", $0) } ?? "-") mode=\(f.mode.map(String.init) ?? "-") status=\(f.status.rawValue)")
        }
        out.append("")
        out.append("== Runtime ==")
        out.append("Thermal state: \(snap.thermalPressure.localizedName)")
        out.append("Refresh interval: \(settings.refreshInterval) s (effective \(monitor.effectiveInterval) s, on battery: \(monitor.isOnBattery))")
        out.append(String(format: "Last sample duration: %.2f ms", snap.sampleDuration * 1000))
        out.append("History: \(monitor.history.sampleCount) raw samples, ~\(monitor.history.estimatedMemoryBytes / 1024) KiB in memory")
        out.append("Persistent history: \(settings.persistentHistory) — file size: \(history.persistence.fileSize.map { "\($0 / 1024) KiB" } ?? "-")")
        if let e = history.lastError { out.append("History storage error: \(e)") }
        out.append("Memory (resident): \(ProcessMetrics.residentMemoryMB().map { String(format: "%.1f MB", $0) } ?? "-")")
        return out.joined(separator: "\n") + "\n"
    }
}

/// Métricas do próprio processo (para diagnóstico e relatório de desempenho).
enum ProcessMetrics {
    static func residentMemoryMB() -> Double? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return nil }
        return Double(info.phys_footprint) / 1_048_576
    }
}
