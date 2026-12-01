import Foundation
import Testing
import XCTest
@testable import MTHistory
import MTCore

private func snap(_ t: TimeInterval, _ values: [String: Double]) -> MonitorSnapshot {
    let date = Date(timeIntervalSince1970: t)
    return MonitorSnapshot(timestamp: date, readings: Dictionary(uniqueKeysWithValues: values.map {
        (SensorID($0.key), SensorReading.ok($0.value, at: date))
    }))
}

@Suite("Histórico")
struct HistoryTests {
    let base: TimeInterval = 1_800_000_000

    @Test func appendsAndQueriesRawTier() {
        let h = HistoryStore()
        for i in 0..<60 { h.append(snap(base + Double(i) * 2, ["a": Double(i)])) }
        let pts = h.series("a", range: 60, now: Date(timeIntervalSince1970: base + 118))
        #expect(pts.count == 31)
        #expect(pts.last?.value == 59)
        #expect(h.statistics("a")?.maximum == 59)
        #expect(h.statistics("a")?.minimum == 0)
        #expect(h.statistics("a")?.average == 29.5)
    }

    @Test func ringBufferDoesNotGrowBeyondCapacity() {
        let h = HistoryStore()
        let n = HistoryStore.rawCapacity + 500
        for i in 0..<n { h.append(snap(base + Double(i), ["a": 1])) }
        #expect(h.sampleCount == HistoryStore.rawCapacity)
        let before = h.estimatedMemoryBytes
        for i in n..<(n + 2000) { h.append(snap(base + Double(i), ["a": 1])) }
        #expect(h.estimatedMemoryBytes == before)
    }

    @Test func mediumTierAggregatesMinMaxAvg() {
        let h = HistoryStore()
        // 2 h de dados a cada 2 s: o tier nativo (3600 amostras) cobre exatamente 2 h,
        // por isso pedimos 6 h para forçar o tier de 10 s.
        for i in 0..<3600 { h.append(snap(base + Double(i) * 2, ["a": Double(i % 5)])) }
        let pts = h.series("a", range: 6 * 3600, now: Date(timeIntervalSince1970: base + 7200), maxPoints: 10_000)
        #expect(pts.count > 600 && pts.count <= 721)
        let full = pts.dropLast().filter { $0.value != nil }
        #expect(full.allSatisfy { $0.min == 0 && $0.max == 4 })
        #expect(full.allSatisfy { $0.value! == 2 })
    }

    @Test func gapsAreInsertedForMissingPeriods() {
        let h = HistoryStore()
        for i in 0..<20 { h.append(snap(base + Double(i) * 2, ["a": 40])) }
        // 10 minutos sem dados (ex.: Mac em repouso)
        for i in 0..<20 { h.append(snap(base + 640 + Double(i) * 2, ["a": 41])) }
        let pts = h.series("a", range: 900, now: Date(timeIntervalSince1970: base + 700))
        #expect(pts.contains { $0.value == nil })
    }

    @Test func missingSensorValuesAreNil() {
        let h = HistoryStore()
        h.append(snap(base, ["a": 1, "b": 2]))
        h.append(snap(base + 2, ["a": 1]))
        h.append(snap(base + 4, ["a": 1, "b": 3]))
        let pts = h.series("b", range: 60, now: Date(timeIntervalSince1970: base + 5))
        // Uma leitura em falta isolada (2 s) não corta a linha; a lacuna longa é testada à parte.
        #expect(pts.map(\.value) == [2, 3])
    }

    @Test func outOfOrderSamplesIgnored() {
        let h = HistoryStore()
        h.append(snap(base + 10, ["a": 1]))
        h.append(snap(base + 5, ["a": 2]))
        #expect(h.sampleCount == 1)
    }

    @Test func downsamplePreservesExtremes() {
        let points = (0..<1000).map { HistoryPoint(date: Date(timeIntervalSince1970: base + Double($0)), value: $0 == 500 ? 99 : 40) }
        let d = HistorySeriesProcessing.downsample(points, maxPoints: 100)
        #expect(d.count <= 101)
        #expect(d.compactMap(\.max).max() == 99)
        #expect(HistorySeriesProcessing.summary(d)?.max == 99)
    }

    @Test func resetStatistics() {
        let h = HistoryStore()
        h.append(snap(base, ["a": 50]))
        h.resetStatistics()
        #expect(h.statistics("a") == nil)
        h.append(snap(base + 2, ["a": 30]))
        #expect(h.statistics("a")?.maximum == 30)
    }

    @Test func persistenceRoundTrip() throws {
        let h = HistoryStore()
        let now = Date()
        let start = now.timeIntervalSince1970 - 3000
        for i in 0..<1500 { h.append(snap(start + Double(i) * 2, ["a": Double(i % 7), "fan.0": 1200])) }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let p = HistoryPersistence(fileURL: dir.appendingPathComponent("h.plist"))
        try p.save(h.persistedState())
        let loaded = try #require(try p.load())
        let h2 = HistoryStore()
        h2.restore(loaded, now: now)
        let a = h.series("a", range: 6 * 3600, now: now)
        let b = h2.series("a", range: 6 * 3600, now: now)
        // A série restaurada não contém o intervalo em curso (não persistido).
        #expect(abs(a.count - b.count) <= 1)
        #expect(h2.series("fan.0", range: 6 * 3600, now: now).compactMap(\.value).allSatisfy { $0 == 1200 })
        p.delete()
        #expect(try p.load() == nil)
    }

    @Test func restoredHistoryIsVisibleInShortRanges() throws {
        let now = Date()
        let h = HistoryStore()
        // Sessão anterior: 10 minutos de dados, terminada há 2 minutos.
        let prevStart = now.timeIntervalSince1970 - 720
        for i in 0..<300 { h.append(snap(prevStart + Double(i) * 2, ["a": 40])) }
        let h2 = HistoryStore()
        h2.restore(h.persistedState(), now: now)
        // Nova sessão: 30 s de dados.
        for i in 0..<15 { h2.append(snap(now.timeIntervalSince1970 - 30 + Double(i) * 2, ["a": 50])) }
        let pts = h2.series("a", range: 900, now: now)
        #expect(pts.contains { $0.value == 40 }, "Os dados restaurados devem aparecer no gráfico de 15 min")
        #expect(pts.contains { $0.value == 50 })
        #expect(pts.contains { $0.value == nil }, "O intervalo entre sessões deve aparecer como lacuna")
    }

    @Test func restoreDiscardsOldData() throws {
        let h = HistoryStore()
        let now = Date()
        for i in 0..<100 { h.append(snap(now.timeIntervalSince1970 - 100_000 + Double(i) * 60, ["a": 1])) }
        let h2 = HistoryStore()
        h2.restore(h.persistedState(), maxAge: 86400, now: now)
        #expect(h2.series("a", range: 86400, now: now).compactMap(\.value).isEmpty)
    }

    @Test func corruptFileThrowsReadableError() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".plist")
        try Data("not a plist".utf8).write(to: url)
        #expect(throws: HistoryPersistenceError.self) { try HistoryPersistence(fileURL: url).load() }
        try? FileManager.default.removeItem(at: url)
    }

    @Test func unwritableLocationThrows() {
        let p = HistoryPersistence(fileURL: URL(fileURLWithPath: "/System/forbidden/history.plist"))
        #expect(throws: HistoryPersistenceError.self) { try p.save(HistoryStore().persistedState()) }
    }
}

@Suite("Exportação CSV")
struct CSVTests {
    @Test func formatAndEscaping() {
        let d = SensorDescriptor(id: "smc.Tp01", source: .smc, category: .cpuPerformance,
                                 name: "CPU, \"P\" 1", technicalKey: "Tp01", confidence: .validated)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let csv = CSVExporter.make(series: [(d, [HistoryPoint(date: date, value: 50), HistoryPoint(date: date, value: nil)])],
                                   unit: .fahrenheit, timeZone: TimeZone(identifier: "Europe/Lisbon")!)
        let lines = csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }
        #expect(lines.count == 2)
        #expect(lines[0] == CSVExporter.header)
        #expect(lines[1] == "2027-01-15T08:00:00Z,2027-01-15,08:00:00,smc.Tp01,\"CPU, \"\"P\"\" 1\",cpuPerformance,measured,°F,122.00,122.00,122.00")
    }

    @Test func fanUsesRPM() {
        let d = SensorDescriptor(id: .fan(0), kind: .fanSpeed, source: .smc, category: .fan, name: "Fan 1",
                                 technicalKey: "F0Ac", confidence: .catalog)
        let csv = CSVExporter.make(series: [(d, [HistoryPoint(date: Date(timeIntervalSince1970: 0), value: 1000.4)])], unit: .celsius)
        #expect(csv.contains(",RPM,1000,1000,1000"))
    }
}

/// Medições de desempenho (XCTest).
final class HistoryPerformanceTests: XCTestCase {
    func testAppendPerformance() {
        let ids = (0..<100).map { "s\($0)" }
        measure {
            let h = HistoryStore()
            for i in 0..<1000 {
                h.append(snap(1_800_000_000 + Double(i), Dictionary(uniqueKeysWithValues: ids.map { ($0, Double(i % 50)) })))
            }
        }
    }

    func testMemoryBoundWith100Sensors() {
        let h = HistoryStore()
        let ids = (0..<100).map { "s\($0)" }
        for i in 0..<5000 {
            h.append(snap(1_800_000_000 + Double(i) * 2, Dictionary(uniqueKeysWithValues: ids.map { ($0, 40.0) })))
        }
        // Limite teórico: (3600 + 2160 + 1440) × 8 + 100 × (3600 + 2160 + 1440) × 12 ≈ 8,7 MB
        XCTAssertLessThan(h.estimatedMemoryBytes, 9 * 1024 * 1024)
    }
}

@Suite("Gráficos: sensores inativos vs. períodos sem dados")
struct InactiveGapTests {
    let base: TimeInterval = 1_800_000_000

    @Test func shortInactivityDoesNotBreakTheLine() {
        let h = HistoryStore()
        // 40 s com leitura, 10 s com a GPU inativa (sem valor), 40 s com leitura — a cada 2 s.
        for i in 0..<45 {
            let t = base + Double(i) * 2
            let inactive = (20..<25).contains(i)
            h.append(snap(t, inactive ? ["cpu": 40] : ["cpu": 40, "gpu": 30]))
        }
        let pts = h.series("gpu", range: 300, now: Date(timeIntervalSince1970: base + 90))
        #expect(!pts.contains { $0.value == nil }, "Inatividade curta não deve cortar a linha")
    }

    @Test func longInactivityStillShowsGap() {
        let h = HistoryStore()
        for i in 0..<120 {
            let t = base + Double(i) * 2
            let inactive = (20..<80).contains(i) // 120 s sem valor
            h.append(snap(t, inactive ? ["cpu": 40] : ["cpu": 40, "gpu": 30]))
        }
        let pts = h.series("gpu", range: 600, now: Date(timeIntervalSince1970: base + 240))
        #expect(pts.contains { $0.value == nil }, "Inatividade longa deve aparecer como lacuna")
    }

    @Test func appPausesStillShowGaps() {
        let h = HistoryStore()
        for i in 0..<20 { h.append(snap(base + Double(i) * 2, ["gpu": 30])) }
        for i in 0..<20 { h.append(snap(base + 640 + Double(i) * 2, ["gpu": 31])) } // 10 min sem recolha
        let pts = h.series("gpu", range: 900, now: Date(timeIntervalSince1970: base + 700))
        #expect(pts.contains { $0.value == nil })
    }
}
