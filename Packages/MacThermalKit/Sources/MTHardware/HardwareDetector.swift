import Foundation
import IOKit
import IOKit.ps
import MTCore

/// Identificação do computador através de APIs públicas (sysctl, IORegistry, ProcessInfo).
public enum HardwareDetector {
    public static func detect() -> HardwareProfile {
        let brand = sysctlString("machdep.cpu.brand_string") ?? "?"
        let modelID = sysctlString("hw.model") ?? "?"
        let isAppleSilicon = (sysctlInt("hw.optional.arm64") ?? 0) == 1
        let arch: CPUArchitecture = isAppleSilicon ? .appleSilicon : (brand.lowercased().contains("intel") ? .intel : .unknown)
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osString = "\(os.majorVersion).\(os.minorVersion)" + (os.patchVersion > 0 ? ".\(os.patchVersion)" : "")
        let pCores = sysctlInt("hw.perflevel0.physicalcpu")
        let eCores = sysctlInt("hw.perflevel1.physicalcpu")
        let battery = batteryInstalled()

        #if arch(arm64)
        let procArch = "arm64"
        #elseif arch(x86_64)
        let procArch = "x86_64"
        #else
        let procArch = "?"
        #endif

        return HardwareProfile(
            modelName: modelName(identifier: modelID),
            modelIdentifier: modelID,
            chipName: brand,
            architecture: arch,
            appleSiliconChip: isAppleSilicon ? AppleSiliconChip.parse(brand: brand) : nil,
            processArchitecture: procArch,
            isTranslated: (sysctlInt("sysctl.proc_translated") ?? 0) == 1,
            osVersion: osString,
            osBuild: sysctlString("kern.osversion") ?? "?",
            memoryBytes: ProcessInfo.processInfo.physicalMemory,
            physicalCores: sysctlInt("hw.physicalcpu") ?? ProcessInfo.processInfo.processorCount,
            logicalCores: sysctlInt("hw.logicalcpu") ?? ProcessInfo.processInfo.processorCount,
            performanceCores: isAppleSilicon ? pCores : nil,
            efficiencyCores: isAppleSilicon ? eCores : nil,
            hasBattery: battery,
            isPortable: battery || modelID.lowercased().contains("book"))
    }

    // MARK: Nome comercial

    /// Nome comercial: em Apple Silicon vem do IODeviceTree ("Mac mini (2024)");
    /// em Intel deriva do identificador (ex.: "MacBookPro16,1" → "MacBook Pro").
    static func modelName(identifier: String) -> String {
        if let name = deviceTreeProductName(), !name.isEmpty { return name }
        return marketingFamily(identifier: identifier)
    }

    public static func marketingFamily(identifier: String) -> String {
        let families: [(String, String)] = [
            ("MacBookPro", "MacBook Pro"), ("MacBookAir", "MacBook Air"), ("MacBook", "MacBook"),
            ("iMacPro", "iMac Pro"), ("iMac", "iMac"), ("Macmini", "Mac mini"),
            ("MacPro", "Mac Pro"), ("Mac", "Mac"),
        ]
        for (prefix, name) in families where identifier.hasPrefix(prefix) { return name }
        return "Mac"
    }

    private static func deviceTreeProductName() -> String? {
        let entry = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        guard entry != 0 else { return nil }
        defer { IOObjectRelease(entry) }
        guard let prop = IORegistryEntryCreateCFProperty(entry, "product-name" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() else { return nil }
        if let data = prop as? Data {
            return String(decoding: data.prefix { $0 != 0 }, as: UTF8.self)
        }
        return prop as? String
    }

    // MARK: Bateria

    public static func batteryInstalled() -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        let v = IORegistryEntryCreateCFProperty(service, "BatteryInstalled" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue()
        return (v as? Bool) ?? false
    }

    // MARK: sysctl

    public static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(decoding: buf.prefix { $0 != 0 }, as: UTF8.self)
    }

    public static func sysctlInt(_ name: String) -> Int? {
        var v: Int64 = 0
        var size = MemoryLayout<Int64>.size
        guard sysctlbyname(name, &v, &size, nil, 0) == 0 else { return nil }
        if size == 4 { return Int(Int32(truncatingIfNeeded: v)) }
        return Int(v)
    }
}

/// Leitura da temperatura reportada pelo controlador da bateria (AppleSmartBattery).
public enum BatteryTemperatureReader {
    /// Temperatura em °C, ou nil se não existir bateria instalada.
    public static func read() -> Double? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        func prop(_ k: String) -> Any? {
            IORegistryEntryCreateCFProperty(service, k as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
        guard (prop("BatteryInstalled") as? Bool) == true else { return nil }
        // "Temperature" está em centésimas de grau Celsius.
        guard let raw = (prop("Temperature") as? NSNumber)?.doubleValue, raw > 0 else { return nil }
        return raw / 100
    }
}

/// Fonte de alimentação atual (API pública IOKit.ps).
public enum PowerSourceInfo {
    public static func isOnBattery() -> Bool {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(blob)?.takeUnretainedValue() as String? else { return false }
        return type == kIOPMBatteryPowerKey
    }
}
