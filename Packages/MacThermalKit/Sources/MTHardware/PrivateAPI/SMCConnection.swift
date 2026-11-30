import Foundation
import IOKit

// ---------------------------------------------------------------------------------------------
// INTERFACE NÃO DOCUMENTADA — AppleSMC user client
//
// A Apple não publica a interface do System Management Controller. O formato da estrutura
// `SMCParamStruct` e os seletores abaixo são conhecidos publicamente (Linux applesmc, projetos
// de código aberto) e mantêm-se estáveis desde os Mac Intel até ao Apple Silicon (M1–M4).
//
// GARANTIAS DESTE MÓDULO
// - Apenas operações de LEITURA: seletores 5 (ler valor), 8 (chave por índice) e 9 (informação
//   da chave). O seletor de escrita (6) não existe neste código e nunca é enviado.
// - Todas as falhas são devolvidas como erros; nenhuma falha termina a aplicação.
// - Não requer privilégios de administrador; incompatível com App Sandbox (por isso a app não é
//   sandboxed — ver SECURITY.md).
// ---------------------------------------------------------------------------------------------

/// Estrutura de parâmetros do AppleSMC (80 bytes). A disposição tem de coincidir com o kernel.
struct SMCParamStruct {
    struct Version { var major: UInt8 = 0, minor: UInt8 = 0, build: UInt8 = 0, reserved: UInt8 = 0; var release: UInt16 = 0 }
    struct PLimitData { var version: UInt16 = 0, length: UInt16 = 0; var cpuPLimit: UInt32 = 0, gpuPLimit: UInt32 = 0, memPLimit: UInt32 = 0 }
    struct KeyInfo { var dataSize: UInt32 = 0; var dataType: UInt32 = 0; var dataAttributes: UInt8 = 0 }
    typealias Bytes32 = (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                         UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                         UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                         UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8)

    var key: UInt32 = 0
    var vers = Version()
    var pLimitData = PLimitData()
    var keyInfo = KeyInfo()
    var padding: UInt16 = 0
    var result: UInt8 = 0
    var status: UInt8 = 0
    var data8: UInt8 = 0
    var data32: UInt32 = 0
    var bytes: Bytes32 = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
}

public enum SMCError: Error, Equatable, CustomStringConvertible {
    case serviceNotFound
    case openFailed(kern_return_t)
    case notOpen
    case callFailed(kern_return_t)
    case keyNotFound(String)
    case smcResult(UInt8)
    case invalidSize

    public var description: String {
        switch self {
        case .serviceNotFound: return "AppleSMC service not found"
        case .openFailed(let r): return String(format: "IOServiceOpen failed (0x%08x)", r)
        case .notOpen: return "SMC connection not open"
        case .callFailed(let r): return String(format: "IOConnectCallStructMethod failed (0x%08x)", r)
        case .keyNotFound(let k): return "SMC key not found: \(k)"
        case .smcResult(let r): return String(format: "SMC result 0x%02x", r)
        case .invalidSize: return "Invalid SMC data size"
        }
    }

    /// Erros que indicam perda da ligação (justificam reabrir).
    public var isConnectionFailure: Bool {
        switch self {
        case .notOpen, .callFailed, .openFailed, .serviceNotFound: return true
        default: return false
        }
    }
}

public struct SMCKeyInfo: Sendable, Hashable {
    public var size: Int
    public var type: String
    public init(size: Int, type: String) {
        self.size = size
        self.type = type
    }
}

/// Valor bruto lido do SMC.
public struct SMCRawValue: Sendable {
    public var key: String
    public var info: SMCKeyInfo
    public var bytes: [UInt8]
    public init(key: String, info: SMCKeyInfo, bytes: [UInt8]) {
        self.key = key
        self.info = info
        self.bytes = bytes
    }
    public var numeric: Double? { SMCValueDecoder.decode(type: info.type, bytes: bytes) }
}

/// Abstração para permitir testes sem hardware.
public protocol SMCReading: AnyObject {
    func open() throws
    func close()
    var isOpen: Bool { get }
    func keyCount() throws -> Int
    func key(at index: Int) throws -> String
    func keyInfo(_ key: String) throws -> SMCKeyInfo
    func read(_ key: String) throws -> SMCRawValue
}

/// Ligação real ao AppleSMC. Não é thread-safe: usar a partir de um único contexto (o recolhedor).
public final class SMCConnection: SMCReading {
    private enum Selector: UInt8 {
        case readKey = 5
        case keyFromIndex = 8
        case keyInfo = 9
    }
    private static let kernelIndexSMC: UInt32 = 2
    private static let resultKeyNotFound: UInt8 = 0x84

    private var connection: io_connect_t = 0
    private var infoCache: [UInt32: SMCKeyInfo] = [:]

    public init() {}
    deinit { close() }

    public var isOpen: Bool { connection != 0 }

    public func open() throws {
        if isOpen { return }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { throw SMCError.serviceNotFound }
        defer { IOObjectRelease(service) }
        var conn: io_connect_t = 0
        let r = IOServiceOpen(service, mach_task_self_, 0, &conn)
        guard r == kIOReturnSuccess, conn != 0 else { throw SMCError.openFailed(r) }
        connection = conn
    }

    public func close() {
        if connection != 0 {
            IOServiceClose(connection)
            connection = 0
        }
        infoCache.removeAll()
    }

    private func call(_ input: inout SMCParamStruct) throws -> SMCParamStruct {
        guard isOpen else { throw SMCError.notOpen }
        var output = SMCParamStruct()
        var outSize = MemoryLayout<SMCParamStruct>.stride
        let r = IOConnectCallStructMethod(connection, Self.kernelIndexSMC, &input,
                                          MemoryLayout<SMCParamStruct>.stride, &output, &outSize)
        guard r == kIOReturnSuccess else { throw SMCError.callFailed(r) }
        return output
    }

    public func keyCount() throws -> Int {
        let v = try read("#KEY")
        guard v.bytes.count >= 4 else { throw SMCError.invalidSize }
        return Int(v.bytes.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) })
    }

    public func key(at index: Int) throws -> String {
        var input = SMCParamStruct()
        input.data8 = Selector.keyFromIndex.rawValue
        input.data32 = UInt32(index)
        let out = try call(&input)
        guard out.result == 0 else { throw SMCError.smcResult(out.result) }
        return FourCC.string(out.key)
    }

    public func keyInfo(_ key: String) throws -> SMCKeyInfo {
        let code = FourCC.code(key)
        if let cached = infoCache[code] { return cached }
        var input = SMCParamStruct()
        input.key = code
        input.data8 = Selector.keyInfo.rawValue
        let out = try call(&input)
        if out.result == Self.resultKeyNotFound { throw SMCError.keyNotFound(key) }
        guard out.result == 0 else { throw SMCError.smcResult(out.result) }
        let info = SMCKeyInfo(size: Int(out.keyInfo.dataSize), type: FourCC.string(out.keyInfo.dataType))
        infoCache[code] = info
        return info
    }

    public func read(_ key: String) throws -> SMCRawValue {
        let info = try keyInfo(key)
        guard info.size > 0, info.size <= 32 else { throw SMCError.invalidSize }
        var input = SMCParamStruct()
        input.key = FourCC.code(key)
        input.keyInfo.dataSize = UInt32(info.size)
        input.data8 = Selector.readKey.rawValue
        let out = try call(&input)
        if out.result == Self.resultKeyNotFound { throw SMCError.keyNotFound(key) }
        guard out.result == 0 else { throw SMCError.smcResult(out.result) }
        let bytes = withUnsafeBytes(of: out.bytes) { Array($0.prefix(info.size)) }
        return SMCRawValue(key: key, info: info, bytes: bytes)
    }

    /// Lê um valor numérico (nil se a chave não existir ou não for numérica).
    public func number(_ key: String) -> Double? {
        (try? read(key))?.numeric
    }
}
