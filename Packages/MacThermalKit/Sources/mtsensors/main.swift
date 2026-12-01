// mtsensors — ferramenta de diagnóstico (só leitura) que usa o mesmo motor da aplicação.
// Uso: mtsensors [--all] [--samples N] [--watch SEGUNDOS [--category gpu]]
import Foundation
import MTCore
import MTHardware
import MTMonitoring

let args = CommandLine.arguments
let includeUnidentified = args.contains("--all")
let samples = args.firstIndex(of: "--samples").flatMap { Int(args[$0 + 1]) } ?? 2

let profile = HardwareDetector.detect()
print("Modelo: \(profile.modelName) [\(profile.modelIdentifier)] — \(profile.chipName)")
print("Arquitetura do processo: \(profile.processArchitecture)\(profile.isTranslated ? " (Rosetta 2)" : "") — macOS \(profile.osVersion) (\(profile.osBuild))")
let engine = MonitoringEngine.live(profile: profile)
let inv = engine.discover(options: MonitoringOptions(includeUnidentified: includeUnidentified))
for p in inv.providers { print("Fornecedor \(p.id): \(p.health.rawValue) — \(p.detail)") }
// Modo de observação: estado de uma categoria a cada 2 s (diagnóstico de leituras intermitentes).
if let w = args.firstIndex(of: "--watch").flatMap({ Int(args[$0 + 1]) }) {
    let cat = args.firstIndex(of: "--category").flatMap { SensorCategory(rawValue: args[$0 + 1]) } ?? .gpu
    let members = inv.sensors.filter { $0.category == cat && $0.aggregation == .measured }
    let avg = SensorID.derived(cat, .average)
    let t0 = Date()
    while Date().timeIntervalSince(t0) < Double(w) {
        let s = engine.sample().snapshot
        let st = Dictionary(grouping: members, by: { s.readings[$0.id]?.status.rawValue ?? "nil" }).mapValues(\.count)
        let a = s.readings[avg]
        let vals = members.map { m in s.readings[m.id].map { "\(m.technicalKey)=\($0.value.map { String(format: "%.1f", $0) } ?? "-")/\($0.status.rawValue.prefix(3))" } ?? "\(m.technicalKey)=nil" }
        print(String(format: "%6.1fs", Date().timeIntervalSince(t0)), "avg=\(a?.value.map { String(format: "%.2f", $0) } ?? "—")/\(a?.status.rawValue ?? "nil")",
              "dup=\(s.duplicates.count)", st, vals.joined(separator: " "))
        Thread.sleep(forTimeInterval: 2)
    }
    exit(0)
}
var snap = engine.sample().snapshot
for _ in 1..<max(samples, 1) { Thread.sleep(forTimeInterval: 1); snap = engine.sample().snapshot }
print("")
for d in inv.sensors {
    let r = snap.readings[d.id]
    let v = r?.value.map { d.kind == .fanSpeed ? String(format: "%7.0f RPM", $0) : String(format: "%7.2f °C", $0) } ?? "      —   "
    print(String(format: "%-28@ %-16@ %@  %-20@ %@", d.id.rawValue as NSString, d.category.rawValue as NSString, v as NSString,
                 (r?.status.rawValue ?? "-") as NSString, d.name as NSString))
}
print("\nVentoinhas: \(inv.fanAvailability.rawValue)")
for f in snap.fans { print("  Ventoinha \(f.index + 1): \(f.actual.map { String(format: "%.0f", $0) } ?? "—") RPM (mín. \(f.minimum ?? 0), máx. \(f.maximum ?? 0), estado \(f.status.rawValue))") }
print("Estado térmico do macOS: \(snap.thermalPressure.localizedName)")
print(String(format: "Duração da última recolha: %.2f ms", snap.sampleDuration * 1000))
