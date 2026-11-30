import Foundation
import MTCore

/// Exportação de séries para CSV (RFC 4180, separador vírgula, ponto decimal, UTF-8).
///
/// Colunas: timestamp_utc, local_date, local_time, sensor_id, sensor_name, category,
/// aggregation, unit, value, min, max
public enum CSVExporter {
    public static let header = "timestamp_utc,local_date,local_time,sensor_id,sensor_name,category,aggregation,unit,value,min,max"

    public static func make(series: [(descriptor: SensorDescriptor, points: [HistoryPoint])],
                            unit: TemperatureUnit, timeZone: TimeZone = .current) -> String {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        iso.timeZone = TimeZone(identifier: "UTC")
        let dateF = DateFormatter()
        dateF.locale = Locale(identifier: "en_US_POSIX")
        dateF.timeZone = timeZone
        dateF.dateFormat = "yyyy-MM-dd"
        let timeF = DateFormatter()
        timeF.locale = Locale(identifier: "en_US_POSIX")
        timeF.timeZone = timeZone
        timeF.dateFormat = "HH:mm:ss"

        var lines = [header]
        for (d, points) in series {
            let isTemp = d.kind == .temperature
            let unitSymbol = isTemp ? unit.symbol : "RPM"
            func conv(_ v: Double?) -> String {
                guard let v, v.isFinite else { return "" }
                let x = isTemp ? unit.convert(fromCelsius: v) : v
                return String(format: isTemp ? "%.2f" : "%.0f", locale: Locale(identifier: "en_US_POSIX"), x)
            }
            for p in points where p.value != nil {
                let fields = [
                    iso.string(from: p.date), dateF.string(from: p.date), timeF.string(from: p.date),
                    d.id.rawValue, d.name, d.category.rawValue, d.aggregation.rawValue, unitSymbol,
                    conv(p.value), conv(p.min), conv(p.max),
                ]
                lines.append(fields.map(escape).joined(separator: ","))
            }
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    static func escape(_ s: String) -> String {
        if s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }
}
