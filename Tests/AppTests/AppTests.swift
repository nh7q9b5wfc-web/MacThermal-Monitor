import XCTest
import AppKit
import MTCore
@testable import MacThermal_Monitor

@MainActor
final class AppSettingsTests: XCTestCase {
    func testEmptyJSONGivesDefaults() throws {
        let s = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(s, AppSettings())
        XCTAssertEqual(s.refreshInterval, 2, "O intervalo por omissão tem de ser 2 s")
    }

    func testPartialJSONKeepsOtherDefaults() throws {
        let s = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"temperatureUnit":"fahrenheit","showDockIcon":false}"#.utf8))
        XCTAssertEqual(s.temperatureUnit, .fahrenheit)
        XCTAssertFalse(s.showDockIcon)
        XCTAssertEqual(s.menuBar, MenuBarSettings())
    }

    func testInvalidIntervalFallsBackToDefault() throws {
        let s = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"refreshInterval":3}"#.utf8))
        XCTAssertEqual(s.refreshInterval, 2)
    }

    func testRoundTripPreservesEverything() throws {
        var s = AppSettings()
        s.menuBar.items.swapAt(0, 1)
        s.menuBar.items.append(MenuBarItem(metric: .sensor("smc.TH0x"), enabled: true))
        s.alerts.enabledMetrics = [Metric.cpu.key]
        s.alerts.sensorThresholds["smc.TH0x"] = 65
        s.favoriteSensors = ["smc.Tg1U"]
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: data), s)
    }

    func testSettingsStorePersists() {
        let suite = "MacThermalMonitorTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let store = SettingsStore(defaults: defaults)
        store.settings.refreshInterval = 10
        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.settings.refreshInterval, 10)
        defaults.removePersistentDomain(forName: suite)
    }
}

final class MetricResolverTests: XCTestCase {
    func d(_ id: SensorID, _ cat: SensorCategory, agg: Aggregation = .measured, include: Bool = true,
           kind: SensorKind = .temperature) -> SensorDescriptor {
        SensorDescriptor(id: id, kind: kind, source: .smc, category: cat, name: id.rawValue, technicalKey: id.rawValue,
                         confidence: .catalog, aggregation: agg, includeInAggregates: include)
    }

    func testPrefersDerivedAverage() {
        let inv = SensorInventory(sensors: [d("smc.Tp01", .cpuPerformance), d("smc.Te05", .cpuEfficiency),
                                            d(.derived(.cpu, .average), .cpu, agg: .average, include: false),
                                            d(.derived(.cpu, .maximum), .cpu, agg: .maximum, include: false)])
        XCTAssertEqual(MetricResolver.sensorID(for: .cpu, inventory: inv), .derived(.cpu, .average))
        XCTAssertEqual(MetricResolver.sensorID(for: .cpuMax, inventory: inv), .derived(.cpu, .maximum))
        XCTAssertNil(MetricResolver.sensorID(for: .gpu, inventory: inv))
    }

    func testFallsBackToSingleSensor() {
        let inv = SensorInventory(sensors: [d("smc.TH0x", .storage)])
        XCTAssertEqual(MetricResolver.sensorID(for: .ssd, inventory: inv), "smc.TH0x")
    }

    func testFanAndBattery() {
        let inv = SensorInventory(sensors: [d(.fan(0), .fan, include: false, kind: .fanSpeed), d(.batteryGauge, .battery)],
                                  fans: [FanDescriptor(index: 0, name: "Fan 1")], fanAvailability: .present)
        XCTAssertEqual(MetricResolver.sensorID(for: .fan(0), inventory: inv), .fan(0))
        XCTAssertNil(MetricResolver.sensorID(for: .fan(1), inventory: inv))
        XCTAssertEqual(MetricResolver.sensorID(for: .battery, inventory: inv), .batteryGauge)
        XCTAssertTrue(MetricResolver.availableMetrics(inventory: inv).contains(.fan(0)))
    }

    func testThermalLevel() {
        XCTAssertEqual(ThermalLevel.forTemperature(80, threshold: 95), .normal)
        XCTAssertEqual(ThermalLevel.forTemperature(86, threshold: 95), .warm)
        XCTAssertEqual(ThermalLevel.forTemperature(95, threshold: 95), .hot)
        XCTAssertEqual(ThermalLevel.forTemperature(nil, threshold: 95), .normal)
    }

    @MainActor
    func testAlertRulesFromSettings() {
        var a = AlertSettings()
        a.enabledMetrics = [Metric.cpu.key, Metric.ssd.key]
        a.thresholds[Metric.ssd.key] = 60
        a.sensorThresholds["smc.Tg1U"] = 80
        let rules = AlertCoordinator.rules(from: a)
        XCTAssertEqual(rules.count, 3)
        XCTAssertEqual(rules.first { $0.rule.id == Metric.ssd.key }?.rule.threshold, 60)
        XCTAssertEqual(rules.first { $0.rule.id == Metric.cpu.key }?.rule.threshold, 95)
    }
}

@MainActor
final class MenuBarRendererTests: XCTestCase {
    func seg(_ v: String) -> MenuBarSegment {
        MenuBarSegment(symbol: nil, name: "CPU", value: v, widthTemplate: "88°C", level: .normal, accessibility: "")
    }

    func testWidthIsStableAcrossValues() {
        let ap = NSAppearance(named: .darkAqua)!
        let a = MenuBarRenderer.render(segments: [seg("8°C")], style: .detailed, showAppIcon: false, separator: true, colored: false, appearance: ap, height: 22)
        let b = MenuBarRenderer.render(segments: [seg("48°C")], style: .detailed, showAppIcon: false, separator: true, colored: false, appearance: ap, height: 22)
        XCTAssertEqual(a.size.width, b.size.width, "A largura do indicador não pode variar com o valor")
    }

    func testTemplateOnlyWithoutColors() {
        let ap = NSAppearance(named: .aqua)!
        XCTAssertTrue(MenuBarRenderer.render(segments: [seg("40°C")], style: .compact, showAppIcon: true, separator: false, colored: false, appearance: ap).isTemplate)
        XCTAssertFalse(MenuBarRenderer.render(segments: [seg("40°C")], style: .compact, showAppIcon: true, separator: false, colored: true, appearance: ap).isTemplate)
    }

    func testCompactIsNarrowerThanDetailed() {
        let ap = NSAppearance(named: .aqua)!
        let segs = [seg("40°C"), seg("41°C"), seg("42°C")]
        let d = MenuBarRenderer.render(segments: segs, style: .detailed, showAppIcon: false, separator: true, colored: false, appearance: ap)
        let c = MenuBarRenderer.render(segments: segs, style: .compact, showAppIcon: false, separator: true, colored: false, appearance: ap)
        XCTAssertLessThan(c.size.width, d.size.width)
    }

    func testIconOnly() {
        let img = MenuBarRenderer.render(segments: [], style: .detailed, showAppIcon: true, separator: true, colored: false, appearance: NSAppearance(named: .aqua)!)
        XCTAssertEqual(img.size.width, 16)
    }
}

final class LocalizationTests: XCTestCase {
    func testPortugueseTableCoversEnglish() throws {
        let bundle = Bundle(for: LocalizationTests.self)
        _ = bundle
        let app = Bundle.main
        guard let pt = app.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: "pt-PT"),
              let en = app.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: "en") else {
            return XCTFail("Tabelas de localização em falta")
        }
        let ptD = NSDictionary(contentsOf: pt) as! [String: String]
        let enD = NSDictionary(contentsOf: en) as! [String: String]
        XCTAssertEqual(Set(ptD.keys), Set(enD.keys))
        XCTAssertGreaterThan(ptD.count, 200)
    }
}
