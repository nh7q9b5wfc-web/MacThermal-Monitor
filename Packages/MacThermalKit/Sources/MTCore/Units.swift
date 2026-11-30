import Foundation

public enum TemperatureUnit: String, Codable, Sendable, CaseIterable, Identifiable {
    case celsius
    case fahrenheit

    public var id: String { rawValue }
    public var symbol: String { self == .celsius ? "°C" : "°F" }
    public var localizedName: String { L10n.string("unit.\(rawValue)") }

    /// Converte um valor em graus Celsius para esta unidade.
    public func convert(fromCelsius c: Double) -> Double {
        switch self {
        case .celsius: return c
        case .fahrenheit: return c * 9 / 5 + 32
        }
    }

    /// Converte um valor nesta unidade para graus Celsius.
    public func toCelsius(_ v: Double) -> Double {
        switch self {
        case .celsius: return v
        case .fahrenheit: return (v - 32) * 5 / 9
        }
    }

    /// Converte uma diferença de temperatura (ex.: histerese) de Celsius para esta unidade.
    public func convertDelta(fromCelsius d: Double) -> Double {
        self == .celsius ? d : d * 9 / 5
    }
}

/// Formatação consistente de valores (algarismos fixos, unidades opcionais).
public struct ValueFormatter: Sendable {
    public var unit: TemperatureUnit
    public var decimals: Int
    public var showUnit: Bool
    public var locale: Locale

    public init(unit: TemperatureUnit = .celsius, decimals: Int = 0, showUnit: Bool = true,
                locale: Locale = .current) {
        self.unit = unit
        self.decimals = max(0, min(decimals, 2))
        self.showUnit = showUnit
        self.locale = locale
    }

    /// Formata uma temperatura em Celsius na unidade configurada.
    public func temperature(_ celsius: Double?) -> String {
        guard let c = celsius, c.isFinite else { return "—" }
        let v = unit.convert(fromCelsius: c)
        let num = number(v, decimals: decimals)
        return showUnit ? "\(num)\(unit.symbol)" : "\(num)°"
    }

    /// Formata uma velocidade de ventoinha.
    public func rpm(_ value: Double?) -> String {
        guard let v = value, v.isFinite else { return "—" }
        let num = number(v.rounded(), decimals: 0)
        return showUnit ? "\(num) RPM" : num
    }

    public func value(_ v: Double?, kind: SensorKind) -> String {
        kind == .fanSpeed ? rpm(v) : temperature(v)
    }

    public func number(_ v: Double, decimals: Int) -> String {
        // Sem agrupamento de milhares (evita "1 000 RPM" e variações de largura); apenas o
        // separador decimal segue a língua.
        var r = String(format: "%.\(decimals)f", v)
        if Double(r) == 0 && r.hasPrefix("-") { r.removeFirst() } // evita "-0"
        if decimals > 0, let sep = locale.decimalSeparator, sep != "." { r = r.replacingOccurrences(of: ".", with: sep) }
        return r
    }
}
