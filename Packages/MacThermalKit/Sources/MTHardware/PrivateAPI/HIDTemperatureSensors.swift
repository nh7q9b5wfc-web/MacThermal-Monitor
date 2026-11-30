import Foundation
import IOKit

// ---------------------------------------------------------------------------------------------
// INTERFACE PRIVADA — IOHIDEventSystemClient (Apple Silicon)
//
// Nos Mac Apple Silicon, vários sensores de temperatura (PMU, NAND, bateria e, em algumas
// gerações, clusters de CPU/GPU) são expostos como serviços HID do fornecedor Apple
// (UsagePage 0xff00, Usage 5). As funções usadas não constam dos cabeçalhos públicos do SDK.
//
// PROTEÇÕES
// - Todos os símbolos são resolvidos dinamicamente com dlsym: se a Apple os remover numa
//   atualização, o leitor fica simplesmente indisponível (sem falhar no arranque).
// - Só é ativado em arquitetura arm64.
// - Apenas leitura de eventos; nenhuma propriedade é alterada.
// ---------------------------------------------------------------------------------------------

/// Um serviço HID de temperatura.
public struct HIDSensorInfo: Sendable, Hashable {
    /// Nome publicado pela Apple (propriedade "Product").
    public var name: String
    /// Índice entre serviços com o mesmo nome (1-based, ordenado por RegistryID).
    public var ordinal: Int
    /// Quantos serviços partilham este nome.
    public var sameNameCount: Int
    public var registryID: UInt64

    public init(name: String, ordinal: Int, sameNameCount: Int, registryID: UInt64) {
        self.name = name
        self.ordinal = ordinal
        self.sameNameCount = sameNameCount
        self.registryID = registryID
    }

    public var stableKey: String { "\(name)#\(ordinal)" }
}

public protocol HIDTemperatureReading: AnyObject {
    var isAvailable: Bool { get }
    func discover() -> [HIDSensorInfo]
    /// Valores em °C indexados por `stableKey`. Ausente = sem evento.
    func readAll() -> [String: Double]
}

public final class HIDTemperatureSensors: HIDTemperatureReading {
    private typealias ClientCreate = @convention(c) (CFAllocator?) -> Unmanaged<AnyObject>?
    private typealias ClientSetMatching = @convention(c) (AnyObject, CFDictionary) -> Int32
    private typealias ClientCopyServices = @convention(c) (AnyObject) -> Unmanaged<CFArray>?
    private typealias ServiceCopyProperty = @convention(c) (AnyObject, CFString) -> Unmanaged<AnyObject>?
    private typealias ServiceCopyEvent = @convention(c) (AnyObject, Int64, Int32, Int64) -> Unmanaged<AnyObject>?
    private typealias EventGetFloat = @convention(c) (AnyObject, Int32) -> Double

    private static let eventTypeTemperature: Int64 = 15
    private static let temperatureField: Int32 = Int32(15 << 16)

    private struct API {
        let create: ClientCreate
        let setMatching: ClientSetMatching
        let copyServices: ClientCopyServices
        let copyProperty: ServiceCopyProperty
        let copyEvent: ServiceCopyEvent
        let getFloat: EventGetFloat
    }

    private let api: API?
    private var client: AnyObject?
    private var services: [(info: HIDSensorInfo, service: AnyObject)] = []

    public init() {
        #if arch(arm64)
        api = Self.loadAPI()
        #else
        api = nil
        #endif
    }

    public var isAvailable: Bool { api != nil }

    private static func loadAPI() -> API? {
        guard let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW) else { return nil }
        func sym<T>(_ name: String, _: T.Type) -> T? {
            guard let p = dlsym(handle, name) else { return nil }
            return unsafeBitCast(p, to: T.self)
        }
        guard let create = sym("IOHIDEventSystemClientCreate", ClientCreate.self),
              let setMatching = sym("IOHIDEventSystemClientSetMatching", ClientSetMatching.self),
              let copyServices = sym("IOHIDEventSystemClientCopyServices", ClientCopyServices.self),
              let copyProperty = sym("IOHIDServiceClientCopyProperty", ServiceCopyProperty.self),
              let copyEvent = sym("IOHIDServiceClientCopyEvent", ServiceCopyEvent.self),
              let getFloat = sym("IOHIDEventGetFloatValue", EventGetFloat.self) else { return nil }
        return API(create: create, setMatching: setMatching, copyServices: copyServices,
                   copyProperty: copyProperty, copyEvent: copyEvent, getFloat: getFloat)
    }

    public func discover() -> [HIDSensorInfo] {
        services.removeAll()
        guard let api else { return [] }
        if client == nil { client = api.create(kCFAllocatorDefault)?.takeRetainedValue() }
        guard let client else { return [] }
        let matching = ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary
        _ = api.setMatching(client, matching)
        guard let array = api.copyServices(client)?.takeRetainedValue() as? [AnyObject] else { return [] }

        var raw: [(name: String, reg: UInt64, svc: AnyObject)] = []
        for svc in array {
            guard let name = api.copyProperty(svc, "Product" as CFString)?.takeRetainedValue() as? String else { continue }
            let reg = (api.copyProperty(svc, "RegistryID" as CFString)?.takeRetainedValue() as? NSNumber)?.uint64Value ?? 0
            raw.append((name, reg, svc))
        }
        raw.sort { ($0.name, $0.reg) < ($1.name, $1.reg) }
        let counts = Dictionary(grouping: raw, by: { $0.name }).mapValues(\.count)
        var ordinals: [String: Int] = [:]
        for item in raw {
            let n = (ordinals[item.name] ?? 0) + 1
            ordinals[item.name] = n
            let info = HIDSensorInfo(name: item.name, ordinal: n, sameNameCount: counts[item.name] ?? 1, registryID: item.reg)
            services.append((info, item.svc))
        }
        return services.map(\.info)
    }

    public func readAll() -> [String: Double] {
        guard let api else { return [:] }
        var out: [String: Double] = [:]
        out.reserveCapacity(services.count)
        for (info, svc) in services {
            guard let event = api.copyEvent(svc, Self.eventTypeTemperature, 0, 0)?.takeRetainedValue() else { continue }
            let v = api.getFloat(event, Self.temperatureField)
            if v.isFinite { out[info.stableKey] = v }
        }
        return out
    }
}
