import Foundation
import Testing
@testable import MTMonitoring
import MTHardware
import MTCore

@Suite("Motor de monitorização (simulado)")
struct EngineTests {
    func m4ProSMC() -> MockSMC {
        let smc = MockSMC()
        for (i, k) in ["Tp01", "Tp05", "Tp09", "Tp0D"].enumerated() { smc.setFloat(k, Float(50 + i)) }
        smc.setFloat("Te05", 40)
        smc.setFloat("Te0S", 42)
        smc.setFloat("Tg1U", 35)
        smc.setFloat("Tg1k", 37)
        smc.setFloat("Tm0p", 33)
        smc.setFloat("TH0x", 30)
        smc.setFloat("TCMz", 60)       // não catalogada
        smc.setFloat("Tp1i", 8)        // não catalogada, valor implausível para temperatura de CPU
        smc.values["FNum"] = ("ui8 ", [1])
        smc.setFloat("F0Ac", 1001)
        smc.setFloat("F0Mn", 1000)
        smc.setFloat("F0Mx", 4900)
        smc.setFloat("F0Tg", 1000)
        smc.setUI8("F0Md", 0)
        return smc
    }

    func engine(_ smc: MockSMC, profile: HardwareProfile = Profiles.appleSilicon(4, .pro),
                hid: MockHID? = nil) -> MonitoringEngine {
        var providers: [TemperatureProvider] = [SMCTemperatureProvider(smc: smc)]
        if let hid { providers.append(HIDTemperatureProvider(hid: hid)) }
        return MonitoringEngine(profile: profile, providers: providers, fanProvider: SMCFanProvider(smc: smc),
                                thermalState: { .fair })
    }

    @Test func discoveryUsesCatalogForM4Pro() {
        let e = engine(m4ProSMC())
        let inv = e.discover(options: MonitoringOptions())
        let ids = Set(inv.sensors.map(\.id))
        #expect(ids.contains(.smc("Tp01")))
        #expect(ids.contains(.smc("Tg1U")))
        #expect(!ids.contains(.smc("TCMz")), "Chaves não catalogadas não devem aparecer por omissão")
        #expect(inv.descriptor(.smc("Tp01"))?.category == .cpuPerformance)
        #expect(inv.descriptor(.smc("Tp01"))?.confidence == .validated)
        #expect(inv.descriptor(.smc("Te05"))?.category == .cpuEfficiency)
        #expect(inv.descriptor(.smc("TH0x"))?.category == .storage)
        #expect(inv.fanAvailability == .present)
        #expect(inv.fans.count == 1)
        #expect(ids.contains(.derived(.cpu, .average)))
        #expect(ids.contains(.derived(.cpuPerformance, .maximum)))
        #expect(ids.contains(.derived(.gpu, .average)))
        #expect(!ids.contains(.derived(.memory, .average)), "Um só sensor não gera agregado")
    }

    @Test func baseM4UsesDifferentGPUKeys() {
        let smc = MockSMC()
        smc.setFloat("Tg0G", 30)
        smc.setFloat("Tg1U", 31)
        let inv = engine(smc, profile: Profiles.appleSilicon(4, .base)).discover(options: MonitoringOptions())
        #expect(inv.descriptor(.smc("Tg0G"))?.category == .gpu)
        #expect(inv.descriptor(.smc("Tg1U")) == nil)
        #expect(inv.descriptor(.smc("Tg0G"))?.confidence == .catalog)
    }

    @Test func unidentifiedOptIn() {
        let e = engine(m4ProSMC())
        let inv = e.discover(options: MonitoringOptions(includeUnidentified: true))
        let tcmz = inv.descriptor(.smc("TCMz"))
        #expect(tcmz?.confidence == .unidentified)
        #expect(tcmz?.includeInAggregates == false)
        // Tp1i (8 °C) é plausível fisicamente, mas é "inferido" (prefixo Tp) e não entra em médias.
        #expect(inv.descriptor(.smc("Tp1i"))?.confidence == .inferred)
        #expect(inv.descriptor(.smc("Tp1i"))?.includeInAggregates == false)
    }

    @Test func aggregatesAreCorrect() {
        let e = engine(m4ProSMC())
        e.discover(options: MonitoringOptions())
        let s = e.sample().snapshot
        // CPU: 50,51,52,53,40,42 → média 48, máx 53
        #expect(s.value(.derived(.cpu, .average)) == 48)
        #expect(s.value(.derived(.cpu, .maximum)) == 53)
        #expect(s.value(.derived(.cpuPerformance, .average)) == 51.5)
        #expect(s.value(.derived(.cpuEfficiency, .average)) == 41)
        #expect(s.value(.derived(.gpu, .maximum)) == 37)
        #expect(s.thermalPressure == .fair)
        #expect(s.fans.first?.status == .running)
        #expect(s.fans.first?.percentOfMaximum.map { ($0 * 10).rounded() / 10 } == 20.4)
    }

    @Test func zeroMeansInactiveAndIsExcludedFromAverages() {
        let smc = m4ProSMC()
        let e = engine(smc)
        e.discover(options: MonitoringOptions())
        smc.setFloat("Tp01", 0)
        let s = e.sample().snapshot
        #expect(s.readings[.smc("Tp01")]?.status == .unavailable)
        #expect(s.value(.derived(.cpuPerformance, .average)) == 52) // 51,52,53
    }

    @Test func invalidValuesAreRejected() {
        let smc = m4ProSMC()
        let e = engine(smc)
        e.discover(options: MonitoringOptions())
        smc.setFloat("Tg1U", 900)
        let s = e.sample().snapshot
        #expect(s.readings[.smc("Tg1U")]?.status == .invalid)
        #expect(s.value(.derived(.gpu, .average)) == 37)
    }

    @Test func outOfRangeAtDiscoveryIsRejected() {
        let smc = m4ProSMC()
        smc.setFloat("Tg1k", -9201)
        let inv = engine(smc).discover(options: MonitoringOptions())
        #expect(inv.descriptor(.smc("Tg1k")) == nil)
        #expect(inv.rejected.contains { $0.technicalKey == "Tg1k" })
    }

    @Test func staleThenCommunicationError() {
        let smc = m4ProSMC()
        let e = engine(smc)
        e.discover(options: MonitoringOptions())
        e.staleWindow = 10
        let t0 = Date()
        _ = e.sample(now: t0)
        smc.failingKeys = ["Tp05"]
        let s1 = e.sample(now: t0.addingTimeInterval(4)).snapshot
        #expect(s1.readings[.smc("Tp05")]?.status == .stale)
        #expect(s1.readings[.smc("Tp05")]?.value == 51)
        let s2 = e.sample(now: t0.addingTimeInterval(20)).snapshot
        #expect(s2.readings[.smc("Tp05")]?.status == .communicationError)
        #expect(s2.readings[.smc("Tp05")]?.value == nil)
    }

    @Test func recoversAfterConnectionLoss() {
        let smc = m4ProSMC()
        let e = engine(smc)
        e.discover(options: MonitoringOptions())
        let t0 = Date()
        smc.connectionDown = true
        let s1 = e.sample(now: t0).snapshot
        #expect(s1.readings[.smc("Tp01")]?.status == .communicationError)
        smc.connectionDown = false
        // A recuperação ocorre após a espera (2 s) e provoca nova descoberta.
        let r = e.sample(now: t0.addingTimeInterval(3))
        #expect(r.inventoryChanged)
        #expect(r.snapshot.readings[.smc("Tp01")]?.status == .ok)
    }

    @Test func smcUnavailableDoesNotCrash() {
        let smc = MockSMC()
        smc.openError = .serviceNotFound
        let e = engine(smc)
        let inv = e.discover(options: MonitoringOptions())
        #expect(inv.sensors.isEmpty)
        #expect(inv.fanAvailability == .unknown)
        #expect(inv.providers.first?.health == .unavailable)
        let s = e.sample().snapshot
        #expect(s.readings.isEmpty)
    }

    @Test func passiveCoolingReportsNoFans() {
        let smc = MockSMC()
        smc.setFloat("Tp01", 40)
        smc.values["FNum"] = ("ui8 ", [0])
        let inv = engine(smc).discover(options: MonitoringOptions())
        #expect(inv.fanAvailability == .noFans)
        #expect(inv.fans.isEmpty)
    }

    @Test func multipleFansAndStoppedFan() {
        let smc = MockSMC()
        smc.values["FNum"] = ("ui8 ", [2])
        smc.setFloat("F0Ac", 0)
        smc.setFloat("F0Mx", 5000)
        smc.setFloat("F1Ac", 2500)
        smc.setFloat("F1Mx", 5000)
        let e = engine(smc)
        let inv = e.discover(options: MonitoringOptions())
        #expect(inv.fans.count == 2)
        let fans = e.sample().snapshot.fans
        #expect(fans[0].status == .stopped)
        #expect(fans[1].status == .running)
        #expect(fans[1].percentOfMaximum == 50)
    }

    @Test func fanReadFailureIsCommunicationError() {
        let smc = MockSMC()
        smc.values["FNum"] = ("ui8 ", [1])
        smc.setFloat("F0Ac", 1200)
        let e = engine(smc)
        e.discover(options: MonitoringOptions())
        smc.failingKeys = ["F0Ac"]
        let s = e.sample().snapshot
        #expect(s.fans[0].status == .communicationError)
    }

    @Test func intelSP78AndFPE2() {
        let smc = MockSMC()
        smc.setSP78("TC0P", 55.5)
        smc.setSP78("TC1C", 60)
        smc.setSP78("TC2C", 62)
        smc.setSP78("TG0D", 50)
        smc.values["FNum"] = ("ui8 ", [1])
        smc.setFPE2("F0Ac", 1800)
        smc.setFPE2("F0Mx", 6000)
        let e = engine(smc, profile: Profiles.intel)
        let inv = e.discover(options: MonitoringOptions())
        #expect(inv.descriptor(.smc("TC0P"))?.category == .cpu)
        #expect(inv.descriptor(.smc("TC1C"))?.includeInAggregates == true)
        let s = e.sample().snapshot
        #expect(s.value(.smc("TC0P")) == 55.5)
        #expect(s.value(.derived(.cpu, .average)) == 61)
        #expect(s.fans[0].actual == 1800)
        #expect(s.fans[0].percentOfMaximum == 30)
    }

    @Test func hidClassificationAndDuplicateNames() {
        let hid = MockHID()
        hid.sensors = [("PMU tdie1", 32), ("PMU tdie1", 33), ("PMU tdie2", 34), ("PMU tcal", 51.8),
                       ("PMU tdev2", -9201), ("NAND CH0 temp", 29), ("gas gauge battery", 30), ("XYZ sensor", 31)]
        let smc = MockSMC()
        let e = engine(smc, hid: hid)
        let inv = e.discover(options: MonitoringOptions())
        let hidSensors = inv.sensors.filter { $0.source == .hid }
        #expect(hidSensors.count == 5) // 3 tdie, NAND, bateria
        #expect(!hidSensors.contains { $0.technicalKey.hasPrefix("PMU tcal") })
        #expect(inv.rejected.contains { $0.technicalKey == "PMU tdev2#1" })
        #expect(inv.descriptor(SensorID("hid.NAND CH0 temp#1"))?.category == .storage)
        #expect(inv.descriptor(SensorID("hid.PMU tdie1#2"))?.name.contains("#2") == true)
        #expect(inv.descriptor(SensorID("hid.gas gauge battery#1"))?.category == .battery)
        let s = e.sample().snapshot
        #expect(s.value(.derived(.soc, .average)) == 33)
        // Sensor desconhecido só com a opção ativa.
        let inv2 = e.discover(options: MonitoringOptions(includeUnidentified: true))
        #expect(inv2.descriptor(SensorID("hid.XYZ sensor#1"))?.category == .unidentified)
    }
}

@Suite("Deteção de duplicados")
struct DuplicateTests {
    @Test func identicalChangingValuesAreFlagged() {
        var d = DuplicateDetector()
        let a = SensorID("a"), b = SensorID("b"), c = SensorID("c")
        let now = Date()
        for i in 0..<12 {
            let v = 40 + Double(i % 3)
            d.observe(readings: [a: .ok(v, at: now), b: .ok(v, at: now), c: .ok(v + 0.5, at: now)], groups: [[a, b, c]])
        }
        #expect(d.duplicates[b] == a)
        #expect(d.duplicates[c] == nil)
    }

    @Test func constantValuesAreNotFlagged() {
        var d = DuplicateDetector()
        let a = SensorID("a"), b = SensorID("b")
        for _ in 0..<30 { d.observe(readings: [a: .ok(40, at: Date()), b: .ok(40, at: Date())], groups: [[a, b]]) }
        #expect(d.duplicates.isEmpty, "Valores constantes iguais (ex.: piso de 40 °C) não provam duplicação")
    }

    @Test func singleDivergenceDisprovesForever() {
        var d = DuplicateDetector()
        let a = SensorID("a"), b = SensorID("b")
        d.observe(readings: [a: .ok(40, at: Date()), b: .ok(41, at: Date())], groups: [[a, b]])
        for i in 0..<20 {
            let v = 40 + Double(i % 4)
            d.observe(readings: [a: .ok(v, at: Date()), b: .ok(v, at: Date())], groups: [[a, b]])
        }
        #expect(d.duplicates.isEmpty)
    }
}

@Suite("Catálogo")
struct CatalogTests {
    @Test func generationsDoNotLeak() {
        let m1 = SensorCatalog.smcEntries(for: Profiles.appleSilicon(1, .base))
        let m4 = SensorCatalog.smcEntries(for: Profiles.appleSilicon(4, .pro))
        // Tp09 é núcleo de eficiência no M1 e de desempenho no M4.
        #expect(m1["Tp09"]?.category == .cpuEfficiency)
        #expect(m4["Tp09"]?.category == .cpuPerformance)
    }

    @Test func unknownFutureGenerationHasOnlyCommonKeys() {
        let m9 = SensorCatalog.smcEntries(for: Profiles.appleSilicon(9, .base))
        #expect(m9["Tp01"] == nil)
        #expect(m9["TH0x"]?.category == .storage)
    }

    @Test func intelCatalogHasNoDuplicateKeys() {
        let keys = SensorCatalog.intel.map(\.key)
        #expect(Set(keys).count == keys.count)
        #expect(SensorCatalog.smcEntries(for: Profiles.intel)["TC0P"] != nil)
    }

    @Test func hidRules() {
        if case .known(let c) = SensorCatalog.classifyHID(name: "pACC MTR Temp Sensor3") {
            #expect(c.category == .cpuPerformance)
            #expect(c.index == 3)
        } else { Issue.record("pACC não classificado") }
        if case .known(let c) = SensorCatalog.classifyHID(name: "NAND CH1 temp") {
            #expect(c.index == 1)
        } else { Issue.record("NAND não classificado") }
        if case .excluded = SensorCatalog.classifyHID(name: "PMU tcal") {} else { Issue.record("tcal deveria ser excluído") }
        if case .unknown = SensorCatalog.classifyHID(name: "Something") {} else { Issue.record("deveria ser desconhecido") }
    }
}

@Suite("Plausibilidade dos sensores de die")
struct PlausibilityTests {
    @Test func m4SentinelAndLowValuesAreInactive() {
        let smc = MockSMC()
        smc.setFloat("Tp01", 40.0)   // valor fixo de núcleo inativo (M4)
        smc.setFloat("Tp05", 2.3)    // lixo de núcleo desligado
        smc.setFloat("Tp09", 47.25)  // leitura real
        smc.setFloat("Te05", 42)
        smc.setFloat("TaLP", 5)      // entrada de ar: 5 °C continua válido
        let e = MonitoringEngine(profile: Profiles.appleSilicon(4, .pro), providers: [SMCTemperatureProvider(smc: smc)],
                                 fanProvider: nil, thermalState: { .nominal })
        e.discover(options: MonitoringOptions())
        let s = e.sample().snapshot
        #expect(s.readings[.smc("Tp01")]?.status == .unavailable)
        #expect(s.readings[.smc("Tp05")]?.status == .unavailable)
        #expect(s.readings[.smc("Tp09")]?.status == .ok)
        #expect(s.readings[.smc("TaLP")]?.status == .ok)
        #expect(s.value(.derived(.cpu, .average)) == (47.25 + 42) / 2)
    }

    @Test func sentinelOnlyAppliesToM4() {
        let smc = MockSMC()
        smc.setFloat("Tp01", 40.0)
        smc.setFloat("Tp05", 41.0)
        let e = MonitoringEngine(profile: Profiles.appleSilicon(1, .base), providers: [SMCTemperatureProvider(smc: smc)],
                                 fanProvider: nil, thermalState: { .nominal })
        e.discover(options: MonitoringOptions())
        #expect(e.sample().snapshot.readings[.smc("Tp01")]?.status == .ok)
    }
}

/// Reproduz o comportamento observado no M4 Pro (01/12/2026): com a GPU desligada (power-gating),
/// o SMC devolve valores fixos impossíveis em todas as chaves da GPU (0,0 / −4,0 / 2,4 °C).
@Suite("Componente inativo (GPU em repouso)")
struct InactiveComponentTests {
    func gpuSMC() -> MockSMC {
        let smc = MockSMC()
        smc.setFloat("Tg1U", 31.0)
        smc.setFloat("Tg1k", 30.6)
        smc.setFloat("Tg0K", 30.2)
        smc.setFloat("Tg0k", 37.3)
        smc.setFloat("Te05", 36.5)
        smc.setFloat("Te0S", 36.9)
        return smc
    }

    func gate(_ smc: MockSMC) {
        smc.setFloat("Tg1U", -4.0)
        smc.setFloat("Tg1k", -4.0)
        smc.setFloat("Tg0K", 0.0)
        smc.setFloat("Tg0k", 2.4)
    }

    func engine(_ smc: MockSMC) -> MonitoringEngine {
        let e = MonitoringEngine(profile: Profiles.appleSilicon(4, .pro), providers: [SMCTemperatureProvider(smc: smc)],
                                 fanProvider: nil, thermalState: { .nominal })
        e.discover(options: MonitoringOptions())
        return e
    }

    @Test func gatedGPUKeepsLastRealValueAsStale() throws {
        let smc = gpuSMC()
        let e = engine(smc)
        let t0 = Date()
        let s0 = e.sample(now: t0).snapshot
        let real = try #require(s0.value(.derived(.gpu, .average)))
        gate(smc)
        let s1 = e.sample(now: t0.addingTimeInterval(2)).snapshot
        let avg = try #require(s1.readings[.derived(.gpu, .average)])
        #expect(avg.status == .stale, "GPU em repouso não deve aparecer como «—» de imediato")
        #expect(avg.value == real, "Mantém a última leitura REAL (não inventa valores)")
        #expect(avg.timestamp == t0, "A hora indica quando foi medida")
        #expect(s1.readings[.derived(.gpu, .maximum)]?.status == .stale)
        // Os sensores individuais continuam marcados como inativos.
        #expect(s1.readings[.smc("Tg1U")]?.status == .unavailable)
        // A CPU não é afetada.
        #expect(s1.readings[.derived(.cpu, .average)]?.status == .ok)
    }

    @Test func longInactivityBecomesUnavailable() {
        let smc = gpuSMC()
        let e = engine(smc)
        let t0 = Date()
        _ = e.sample(now: t0)
        gate(smc)
        let s = e.sample(now: t0.addingTimeInterval(61)).snapshot
        #expect(s.readings[.derived(.gpu, .average)]?.status == .unavailable)
        #expect(s.readings[.derived(.gpu, .average)]?.value == nil)
    }

    @Test func recoversWhenGPUWakes() {
        let smc = gpuSMC()
        let e = engine(smc)
        let t0 = Date()
        _ = e.sample(now: t0)
        gate(smc)
        _ = e.sample(now: t0.addingTimeInterval(2))
        smc.setFloat("Tg1U", 33.0); smc.setFloat("Tg1k", 33.0); smc.setFloat("Tg0K", 33.0); smc.setFloat("Tg0k", 33.0)
        let s = e.sample(now: t0.addingTimeInterval(4)).snapshot
        #expect(s.readings[.derived(.gpu, .average)]?.status == .ok)
        #expect(s.value(.derived(.gpu, .average)) == 33)
    }

    @Test func noHoldWithoutPreviousRealValue() {
        let smc = gpuSMC()
        gate(smc)
        let e = engine(smc)
        let s = e.sample().snapshot
        #expect(s.readings[.derived(.gpu, .average)]?.status == .unavailable)
    }
}
