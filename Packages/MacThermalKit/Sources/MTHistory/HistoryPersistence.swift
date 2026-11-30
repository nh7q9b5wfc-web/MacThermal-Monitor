import Foundation
import MTCore

/// Resolução serializada: tempos (Float64) e colunas (Float32) como blocos binários.
public struct PersistedTier: Codable, Sendable {
    public var resolution: Double
    public var times: Data
    public var columns: [String: [Data]] // id → [avg, min, max]

    init(_ tier: HistoryTier) {
        resolution = tier.resolution
        var t: [Double] = []
        t.reserveCapacity(tier.count)
        for i in 0..<tier.count { t.append(tier.times[tier.physical(i)]) }
        times = t.withUnsafeBufferPointer { Data(buffer: $0) }
        var cols: [String: [Data]] = [:]
        for (id, col) in tier.columns {
            func ordered(_ a: [Float]) -> Data {
                var o: [Float] = []
                o.reserveCapacity(tier.count)
                for i in 0..<tier.count { o.append(a[tier.physical(i)]) }
                return o.withUnsafeBufferPointer { Data(buffer: $0) }
            }
            cols[id.rawValue] = [ordered(col.avg), ordered(col.min), ordered(col.max)]
        }
        columns = cols
    }

    func restore(into tier: inout HistoryTier, cutoff: Double) {
        guard resolution == tier.resolution else { return }
        let t: [Double] = times.withUnsafeBytes { Array($0.bindMemory(to: Double.self)) }
        var decoded: [SensorID: [[Float]]] = [:]
        for (k, arrays) in columns where arrays.count == 3 {
            decoded[SensorID(k)] = arrays.map { d in d.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) } }
        }
        tier.clear()
        for (i, time) in t.enumerated() where time >= cutoff && time.isFinite {
            var values: [SensorID: (avg: Double, min: Double, max: Double)] = [:]
            for (id, arr) in decoded where i < arr[0].count && !arr[0][i].isNaN {
                values[id] = (Double(arr[0][i]), Double(arr[1][i]), Double(arr[2][i]))
            }
            tier.push(time: time, values: values)
        }
    }
}

public struct PersistedHistory: Codable, Sendable {
    public static let currentVersion = 1
    public var version: Int
    public var savedAt: Date
    public var medium: PersistedTier
    public var long: PersistedTier
}

public enum HistoryPersistenceError: Error {
    case writeFailed(String)
    case readFailed(String)
}

/// Gravação/leitura do histórico em ficheiro (opcional, controlado pelo utilizador).
public struct HistoryPersistence: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) { self.fileURL = fileURL }

    /// Localização por omissão: ~/Library/Application Support/MacThermal Monitor/history.plist
    public static func defaultURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("MacThermal Monitor", isDirectory: true)
            .appendingPathComponent("history.plist")
    }

    public func save(_ state: PersistedHistory) throws {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let enc = PropertyListEncoder()
            enc.outputFormat = .binary
            try enc.encode(state).write(to: fileURL, options: .atomic)
        } catch {
            throw HistoryPersistenceError.writeFailed(error.localizedDescription)
        }
    }

    public func load() throws -> PersistedHistory? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        do {
            return try PropertyListDecoder().decode(PersistedHistory.self, from: Data(contentsOf: fileURL))
        } catch {
            throw HistoryPersistenceError.readFailed(error.localizedDescription)
        }
    }

    public func delete() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    public var fileSize: Int? {
        (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? NSNumber)?.intValue
    }
}
