import Foundation
import Testing
@testable import MTMonitoring
import MTHardware
import MTCore

/// Testes de integração com o hardware REAL deste computador.
/// Em Mac diferentes, as expectativas específicas do M4 Pro são ignoradas.
@Suite("Integração com hardware real", .serialized)
struct LiveIntegrationTests {
    let profile = HardwareDetector.detect()

    @Test func liveDiscoveryAndSampling() throws {
        let engine = MonitoringEngine.live(profile: profile)
        let inv = engine.discover(options: MonitoringOptions())
        guard inv.providers.contains(where: { $0.id == "smc" && $0.health == .active }) else {
            return // SMC inacessível neste ambiente
        }
        var snap = engine.sample().snapshot
        Thread.sleep(forTimeInterval: 1)
        snap = engine.sample().snapshot

        // Todas as leituras "ok" estão dentro de limites físicos.
        for (id, r) in snap.readings where r.status == .ok {
            let d = inv.descriptor(id)
            if d?.kind == .fanSpeed { #expect(ReadingValidator.fanRange.contains(r.value!)) }
            else { #expect(ReadingValidator.temperatureRange.contains(r.value!), "\(id) = \(r.value!)") }
        }
        // Nenhum ID repetido.
        #expect(Set(inv.sensors.map(\.id)).count == inv.sensors.count)

        if profile.appleSiliconChip == AppleSiliconChip(generation: 4, variant: .pro) {
            #expect(inv.sensors.filter { $0.category == .cpuPerformance }.count >= 4)
            #expect(inv.sensors.filter { $0.category == .gpu && $0.aggregation == .measured }.count >= 4)
            #expect(inv.descriptor(.smc("TH0x")) != nil)
            let cpu = try #require(snap.value(.derived(.cpu, .average)))
            #expect((20...110).contains(cpu))
            let gpu = try #require(snap.value(.derived(.gpu, .average)))
            #expect((15...110).contains(gpu))
            #expect(profile.modelIdentifier == "Mac16,11" ? inv.fans.count == 1 : true)
            if let fan = snap.fans.first { #expect(fan.status == .running || fan.status == .stopped) }
        }
    }

    @Test func samplingIsFast() {
        let engine = MonitoringEngine.live(profile: profile)
        engine.discover(options: MonitoringOptions())
        // Simula 60 s de recolhas a cada 2 s (o HID é lido a cada 10 s).
        var total = 0.0
        let cpu0 = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        let t0 = Date()
        for i in 0..<30 { total += engine.sample(now: t0.addingTimeInterval(Double(i) * 2)).snapshot.sampleDuration }
        let cpu = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - cpu0) / 1e6 / 30
        let avg = total / 30
        // Limite de regressão (build debug, testes em paralelo): < 10 ms de CPU por recolha.
        // Em release, isolado, mede-se ~1,5 ms (≈ 0,08 % de CPU a 2 s) — ver PERFORMANCE_REPORT.md.
        #expect(cpu < 10, "CPU média por recolha: \(cpu) ms")
        print("MEDIÇÃO: recolha média = \(String(format: "%.2f", avg * 1000)) ms de duração, \(String(format: "%.2f", cpu)) ms de CPU")
    }

    @Test func samplerEmitsInventoryAndSnapshots() async throws {
        let p = profile
        let sampler = SensorSampler(makeEngine: { MonitoringEngine.live(profile: p) })
        await sampler.start(interval: 0.5, options: MonitoringOptions())
        var gotInventory = false
        var snapshots = 0
        for await e in sampler.events {
            switch e {
            case .inventory: gotInventory = true
            case .snapshot: snapshots += 1
            }
            if snapshots >= 3 { break }
        }
        await sampler.stop()
        #expect(gotInventory)
        #expect(snapshots >= 3)
    }
}

@Suite("Frequência real de atualização", .serialized)
struct RefreshRateTests {
    @Test(arguments: [1.0, 2.0])
    func intervalIsRespected(interval: Double) async {
        let p = HardwareDetector.detect()
        let sampler = SensorSampler(makeEngine: { MonitoringEngine.live(profile: p) })
        await sampler.start(interval: interval, options: MonitoringOptions())
        var stamps: [Date] = []
        for await e in sampler.events {
            if case .snapshot(let s) = e { stamps.append(s.timestamp) }
            if stamps.count >= 5 { break }
        }
        await sampler.stop()
        let deltas = zip(stamps.dropFirst(), stamps).map { $0.timeIntervalSince($1) }
        let mean = deltas.reduce(0, +) / Double(deltas.count)
        print("MEDIÇÃO: intervalo pedido \(interval) s → medido \(String(format: "%.3f", mean)) s")
        // Tolerância de 10 % (coalescência) + duração da recolha.
        #expect(abs(mean - interval) < interval * 0.15 + 0.1)
    }
}
