import Foundation
import Testing
@testable import MTCore

@Suite("Unidades e formatação")
struct UnitTests {
    @Test func celsiusToFahrenheit() {
        #expect(TemperatureUnit.fahrenheit.convert(fromCelsius: 0) == 32)
        #expect(TemperatureUnit.fahrenheit.convert(fromCelsius: 100) == 212)
        #expect(abs(TemperatureUnit.fahrenheit.toCelsius(98.6) - 37) < 0.0001)
        #expect(TemperatureUnit.fahrenheit.convertDelta(fromCelsius: 5) == 9)
        #expect(TemperatureUnit.celsius.convert(fromCelsius: 42.5) == 42.5)
    }

    @Test func formatterDecimalsAndUnits() {
        let pt = Locale(identifier: "pt_PT")
        #expect(ValueFormatter(unit: .celsius, decimals: 0, showUnit: true, locale: pt).temperature(47.6) == "48°C")
        #expect(ValueFormatter(unit: .celsius, decimals: 1, showUnit: true, locale: pt).temperature(47.64) == "47,6°C")
        #expect(ValueFormatter(unit: .celsius, decimals: 1, showUnit: false, locale: pt).temperature(47.64) == "47,6°")
        #expect(ValueFormatter(unit: .fahrenheit, decimals: 0, showUnit: true, locale: pt).temperature(50) == "122°F")
        #expect(ValueFormatter(locale: pt).temperature(nil) == "—")
        #expect(ValueFormatter(locale: pt).temperature(.nan) == "—")
        #expect(ValueFormatter(showUnit: true, locale: pt).rpm(999.6) == "1000 RPM")
        #expect(ValueFormatter(showUnit: false, locale: pt).rpm(1200) == "1200")
        #expect(ValueFormatter(decimals: 0, locale: pt).temperature(-0.2) == "0°C")
    }

    @Test(arguments: ["pt_PT", "en_US", "fr_FR", "de_DE", "en_PT"])
    func noThousandsGrouping(locale: String) {
        let l = Locale(identifier: locale)
        #expect(ValueFormatter(locale: l).rpm(1234) == "1234 RPM")
        #expect(ValueFormatter(decimals: 1, locale: l).temperature(41.25).hasPrefix("41"))
    }

    @Test func formatterClampsDecimals() {
        #expect(ValueFormatter(decimals: 7).decimals == 2)
        #expect(ValueFormatter(decimals: -1).decimals == 0)
    }
}

@Suite("Identificação do chip")
struct ChipTests {
    @Test(arguments: [
        ("Apple M1", 1, ChipVariant.base), ("Apple M1 Pro", 1, .pro), ("Apple M2 Max", 2, .max),
        ("Apple M2 Ultra", 2, .ultra), ("Apple M3", 3, .base), ("Apple M4 Pro", 4, .pro),
        ("Apple M5", 5, .base), ("Apple M12 Max", 12, .max),
    ])
    func parse(brand: String, gen: Int, variant: ChipVariant) {
        let chip = AppleSiliconChip.parse(brand: brand)
        #expect(chip?.generation == gen)
        #expect(chip?.variant == variant)
    }

    @Test func intelIsNotAppleSilicon() {
        #expect(AppleSiliconChip.parse(brand: "Intel(R) Core(TM) i7-9750H CPU @ 2.60GHz") == nil)
        #expect(AppleSiliconChip.parse(brand: "") == nil)
    }
}

@Suite("Modelos")
struct ModelTests {
    @Test func fanPercent() {
        let f = FanReading(index: 0, actual: 2450, minimum: 1000, maximum: 4900, target: 2400, mode: 0, status: .running)
        #expect(f.percentOfMaximum == 50)
        let none = FanReading(index: 0, actual: 1000, minimum: nil, maximum: nil, target: nil, mode: nil, status: .running)
        #expect(none.percentOfMaximum == nil)
        let over = FanReading(index: 0, actual: 6000, minimum: 0, maximum: 4900, target: nil, mode: nil, status: .running)
        #expect(over.percentOfMaximum == 100)
    }

    @Test func readingUsableValue() {
        let now = Date()
        #expect(SensorReading.ok(40, at: now).usableValue == 40)
        #expect(SensorReading(value: 41, status: .stale, timestamp: now).usableValue == 41)
        #expect(SensorReading(value: 41, status: .invalid, timestamp: now).usableValue == nil)
        #expect(SensorReading.missing(.communicationError, at: now).usableValue == nil)
    }

    @Test func sensorIDConventions() {
        #expect(SensorID.smc("Tp01").rawValue == "smc.Tp01")
        #expect(SensorID.fan(1).isFan)
        #expect(SensorID.derived(.cpu, .average).rawValue == "derived.cpu.avg")
        #expect(SensorID.derived(.gpu, .maximum).isDerived)
        let data = try! JSONEncoder().encode([SensorID("hid.PMU tdie1#2")])
        #expect(String(decoding: data, as: UTF8.self) == "[\"hid.PMU tdie1#2\"]")
    }

    @Test func thermalPressureMapping() {
        #expect(ThermalPressure(.nominal) == .nominal)
        #expect(ThermalPressure(.critical) == .critical)
        #expect(ThermalPressure.serious > ThermalPressure.fair)
    }
}

@Suite("Traduções do pacote")
struct LocalizationCoverageTests {
    static func table(_ lang: String) -> [String: String] {
        guard let url = L10n.bundle.url(forResource: "Localizable", withExtension: "strings",
                                        subdirectory: nil, localization: lang),
              let dict = NSDictionary(contentsOf: url) as? [String: String] else { return [:] }
        return dict
    }

    static var dynamicKeys: [String] {
        var keys: [String] = []
        keys += SensorCategory.allCases.map { "category.\($0.rawValue)" }
        keys += SensorConfidence.allCases.map { "confidence.\($0.rawValue)" }
        keys += ["measured", "avg", "max"].map { "aggregation.\($0)" }
        keys += ["ok", "unavailable", "invalid", "stale", "communicationError"].map { "status.\($0)" }
        keys += ["running", "stopped", "unavailable", "communicationError"].map { "fan.status.\($0)" }
        keys += ["nominal", "fair", "serious", "critical"].flatMap { ["thermal.\($0)", "thermal.\($0).description"] }
        keys += ["active", "unavailable", "failing"].map { "provider.\($0)" }
        keys += ["appleSilicon", "intel", "unknown"].map { "arch.\($0)" }
        keys += TemperatureUnit.allCases.map { "unit.\($0.rawValue)" }
        keys += [60, 300, 900, 1800, 3600, 21600, 86400].map { "range.\($0)" }
        return keys
    }

    @Test(arguments: ["en", "pt-PT"])
    func allDynamicKeysTranslated(lang: String) {
        let t = Self.table(lang)
        #expect(!t.isEmpty, "Tabela \(lang) não encontrada")
        for k in Self.dynamicKeys { #expect(t[k] != nil, "Falta \(k) em \(lang)") }
    }

    @Test func bothLanguagesHaveSameKeys() {
        let en = Set(Self.table("en").keys), pt = Set(Self.table("pt-PT").keys)
        #expect(en == pt, "Diferenças: \(en.symmetricDifference(pt).sorted())")
    }

    @Test func formatSpecifiersMatch() {
        let en = Self.table("en"), pt = Self.table("pt-PT")
        func specs(_ s: String) -> [String] {
            let r = try! NSRegularExpression(pattern: "%(?:\\d+\\$)?[@dlfs]")
            return r.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { (s as NSString).substring(with: $0.range) }
        }
        for (k, v) in en { #expect(specs(v) == specs(pt[k] ?? ""), "Formatos diferentes em \(k)") }
    }
}
