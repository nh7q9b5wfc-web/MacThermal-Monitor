import Foundation
@testable import MTMonitoring
import MTHardware
import MTCore

/// SMC simulado — usado APENAS em testes.
final class MockSMC: SMCReading {
    var values: [String: (type: String, bytes: [UInt8])] = [:]
    var openError: SMCError?
    var failingKeys: Set<String> = []
    var connectionDown = false
    private(set) var isOpen = false

    func open() throws {
        if let e = openError { throw e }
        isOpen = true
    }
    func close() { isOpen = false }
    func keyCount() throws -> Int { values.count }
    func key(at index: Int) throws -> String { values.keys.sorted()[index] }
    func keyInfo(_ key: String) throws -> SMCKeyInfo {
        guard let v = values[key] else { throw SMCError.keyNotFound(key) }
        return SMCKeyInfo(size: v.bytes.count, type: v.type)
    }
    func read(_ key: String) throws -> SMCRawValue {
        if connectionDown { throw SMCError.callFailed(-1) }
        if failingKeys.contains(key) { throw SMCError.smcResult(0x85) }
        guard let v = values[key] else { throw SMCError.keyNotFound(key) }
        return SMCRawValue(key: key, info: SMCKeyInfo(size: v.bytes.count, type: v.type), bytes: v.bytes)
    }

    func setFloat(_ key: String, _ value: Float) {
        values[key] = ("flt ", withUnsafeBytes(of: value) { Array($0) })
    }
    func setSP78(_ key: String, _ value: Double) {
        let raw = UInt16(bitPattern: Int16(value * 256))
        values[key] = ("sp78", [UInt8(raw >> 8), UInt8(raw & 0xff)])
    }
    func setFPE2(_ key: String, _ value: Double) {
        let raw = UInt16(value * 4)
        values[key] = ("fpe2", [UInt8(raw >> 8), UInt8(raw & 0xff)])
    }
    func setUI8(_ key: String, _ value: UInt8) { values[key] = ("ui8 ", [value]) }
}

/// HID simulado — usado APENAS em testes.
final class MockHID: HIDTemperatureReading {
    var isAvailable = true
    var sensors: [(name: String, value: Double)] = []
    func discover() -> [HIDSensorInfo] {
        var ord: [String: Int] = [:]
        let counts = Dictionary(grouping: sensors, by: \.name).mapValues(\.count)
        return sensors.map { s in
            let n = (ord[s.name] ?? 0) + 1
            ord[s.name] = n
            return HIDSensorInfo(name: s.name, ordinal: n, sameNameCount: counts[s.name]!, registryID: UInt64(n))
        }
    }
    func readAll() -> [String: Double] {
        var ord: [String: Int] = [:]
        var out: [String: Double] = [:]
        for s in sensors {
            let n = (ord[s.name] ?? 0) + 1
            ord[s.name] = n
            out["\(s.name)#\(n)"] = s.value
        }
        return out
    }
}

enum Profiles {
    static func appleSilicon(_ gen: Int, _ variant: ChipVariant, battery: Bool = false) -> HardwareProfile {
        HardwareProfile(modelName: "Test Mac", modelIdentifier: "Mac0,0", chipName: "Apple M\(gen)",
                        architecture: .appleSilicon, appleSiliconChip: AppleSiliconChip(generation: gen, variant: variant),
                        processArchitecture: "arm64", isTranslated: false, osVersion: "27.0", osBuild: "X",
                        memoryBytes: 1 << 34, physicalCores: 12, logicalCores: 12, performanceCores: 8,
                        efficiencyCores: 4, hasBattery: battery, isPortable: battery)
    }
    static let intel = HardwareProfile(modelName: "MacBook Pro", modelIdentifier: "MacBookPro16,1",
                                       chipName: "Intel(R) Core(TM) i9", architecture: .intel, appleSiliconChip: nil,
                                       processArchitecture: "x86_64", isTranslated: false, osVersion: "15.0",
                                       osBuild: "X", memoryBytes: 1 << 34, physicalCores: 8, logicalCores: 16,
                                       performanceCores: nil, efficiencyCores: nil, hasBattery: true, isPortable: true)
}
