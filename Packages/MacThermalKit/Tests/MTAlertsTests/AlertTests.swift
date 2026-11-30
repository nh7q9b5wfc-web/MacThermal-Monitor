import Foundation
import Testing
@testable import MTAlerts

@Suite("Alertas")
struct AlertTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    func at(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }

    @Test func requiresMinimumDuration() {
        var e = AlertEvaluator(renotifyInterval: 600)
        let r = AlertRule(id: "cpu", enabled: true, threshold: 90, hysteresis: 5, minimumDuration: 10)
        #expect(e.evaluate(rule: r, value: 95, now: at(0)) == nil)
        #expect(e.state("cpu").phase == .pending)
        #expect(e.evaluate(rule: r, value: 96, now: at(5)) == nil)
        let ev = e.evaluate(rule: r, value: 97, now: at(10))
        #expect(ev?.kind == .triggered)
        #expect(e.state("cpu").phase == .active)
    }

    @Test func briefSpikeDoesNotAlert() {
        var e = AlertEvaluator()
        let r = AlertRule(id: "cpu", enabled: true, threshold: 90, minimumDuration: 10)
        _ = e.evaluate(rule: r, value: 95, now: at(0))
        _ = e.evaluate(rule: r, value: 80, now: at(4))
        #expect(e.state("cpu").phase == .normal)
        #expect(e.evaluate(rule: r, value: 95, now: at(12)) == nil)
    }

    @Test func hysteresisPreventsFlapping() {
        var e = AlertEvaluator(renotifyInterval: 0)
        let r = AlertRule(id: "gpu", enabled: true, threshold: 90, hysteresis: 5, minimumDuration: 0)
        #expect(e.evaluate(rule: r, value: 91, now: at(0))?.kind == .triggered)
        #expect(e.evaluate(rule: r, value: 88, now: at(2)) == nil)   // abaixo do limite mas dentro da histerese
        #expect(e.state("gpu").phase == .active)
        #expect(e.evaluate(rule: r, value: 84.9, now: at(4))?.kind == .cleared)
        #expect(e.state("gpu").phase == .normal)
    }

    @Test func renotifyInterval() {
        var e = AlertEvaluator(renotifyInterval: 300)
        let r = AlertRule(id: "ssd", enabled: true, threshold: 70, minimumDuration: 0)
        #expect(e.evaluate(rule: r, value: 75, now: at(0))?.kind == .triggered)
        #expect(e.evaluate(rule: r, value: 75, now: at(100)) == nil)
        #expect(e.evaluate(rule: r, value: 75, now: at(300))?.kind == .reminder)
    }

    @Test func oscillationRespectsCooldown() {
        var e = AlertEvaluator(renotifyInterval: 600)
        let r = AlertRule(id: "cpu", enabled: true, threshold: 90, hysteresis: 2, minimumDuration: 0)
        #expect(e.evaluate(rule: r, value: 91, now: at(0))?.kind == .triggered)
        #expect(e.evaluate(rule: r, value: 80, now: at(10))?.kind == .cleared)
        // Volta a ultrapassar pouco depois: sem nova notificação dentro do intervalo mínimo.
        #expect(e.evaluate(rule: r, value: 92, now: at(20)) == nil)
        #expect(e.state("cpu").phase == .active)
    }

    @Test func missingValuesDoNotClear() {
        var e = AlertEvaluator()
        let r = AlertRule(id: "cpu", enabled: true, threshold: 90, minimumDuration: 0)
        _ = e.evaluate(rule: r, value: 95, now: at(0))
        #expect(e.evaluate(rule: r, value: nil, now: at(2)) == nil)
        #expect(e.state("cpu").phase == .active)
    }

    @Test func disabledRuleResetsState() {
        var e = AlertEvaluator()
        var r = AlertRule(id: "cpu", enabled: true, threshold: 90, minimumDuration: 0)
        _ = e.evaluate(rule: r, value: 95, now: at(0))
        r.enabled = false
        #expect(e.evaluate(rule: r, value: 95, now: at(1)) == nil)
        #expect(e.state("cpu").phase == .normal)
        #expect(e.activeRuleIDs.isEmpty)
    }
}
