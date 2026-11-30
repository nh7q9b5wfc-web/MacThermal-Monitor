import Foundation

/// Utilitários de códigos FourCC usados pelo SMC.
public enum FourCC {
    public static func code(_ s: String) -> UInt32 {
        var result: UInt32 = 0
        for b in s.utf8.prefix(4) { result = (result << 8) | UInt32(b) }
        // Completa com espaços quando a cadeia tem menos de 4 caracteres.
        for _ in 0..<max(0, 4 - s.utf8.count) { result = (result << 8) | 0x20 }
        return result
    }

    public static func string(_ v: UInt32) -> String {
        let bytes = [UInt8(truncatingIfNeeded: v >> 24), UInt8(truncatingIfNeeded: v >> 16),
                     UInt8(truncatingIfNeeded: v >> 8), UInt8(truncatingIfNeeded: v)]
        return String(decoding: bytes.map { (0x20...0x7e).contains($0) ? $0 : UInt8(ascii: "?") }, as: UTF8.self)
    }
}

/// Descodificação dos formatos numéricos do SMC.
///
/// Formatos suportados (big-endian, exceto `flt `, que usa a ordem nativa do anfitrião):
/// - `flt `  : Float32 IEEE-754 (Apple Silicon e alguns Intel recentes)
/// - `spXY`  : ponto fixo COM sinal, X bits inteiros, Y bits fracionários (hex). Ex.: sp78 → Int16/256
/// - `fpXY`  : ponto fixo SEM sinal (ex.: fpe2 → UInt16/4, usado nas ventoinhas Intel)
/// - `ui8 `, `ui16`, `ui32`, `si8 `, `si16`, `si32` : inteiros
/// - `ioft`  : ponto fixo 48.16 sem sinal, 8 bytes, little-endian
public enum SMCValueDecoder {
    public static func isNumeric(_ type: String) -> Bool {
        decodeFraction(type) != nil || ["flt ", "ui8 ", "ui16", "ui32", "si8 ", "si16", "si32", "ioft"].contains(type)
    }

    /// Bits fracionários de um tipo sp/fp, ou nil se o tipo não for desse formato.
    static func decodeFraction(_ type: String) -> (signed: Bool, fraction: Int)? {
        let chars = Array(type)
        guard chars.count == 4 else { return nil }
        let prefix = String(chars[0...1])
        guard prefix == "sp" || prefix == "fp",
              chars[2].hexDigitValue != nil,
              let frac = chars[3].hexDigitValue else { return nil }
        return (prefix == "sp", frac)
    }

    /// Converte bytes em valor numérico. Devolve nil para tipos não numéricos ou dados insuficientes.
    public static func decode(type: String, bytes: [UInt8]) -> Double? {
        switch type {
        case "flt ":
            guard bytes.count >= 4 else { return nil }
            let v = bytes.withUnsafeBytes { $0.loadUnaligned(as: Float32.self) }
            return v.isFinite ? Double(v) : nil
        case "ui8 ":
            guard bytes.count >= 1 else { return nil }
            return Double(bytes[0])
        case "si8 ":
            guard bytes.count >= 1 else { return nil }
            return Double(Int8(bitPattern: bytes[0]))
        case "ui16":
            guard bytes.count >= 2 else { return nil }
            return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1]))
        case "si16":
            guard bytes.count >= 2 else { return nil }
            return Double(Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1])))
        case "ui32":
            guard bytes.count >= 4 else { return nil }
            return Double(bytes.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) })
        case "si32":
            guard bytes.count >= 4 else { return nil }
            return Double(Int32(bitPattern: bytes.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }))
        case "ioft":
            guard bytes.count >= 8 else { return nil }
            let raw = bytes.prefix(8).enumerated().reduce(UInt64(0)) { $0 | (UInt64($1.element) << (8 * UInt64($1.offset))) }
            return Double(raw) / 65536
        default:
            guard let f = decodeFraction(type), bytes.count >= 2 else { return nil }
            let raw = UInt16(bytes[0]) << 8 | UInt16(bytes[1])
            let divisor = Double(1 << f.fraction)
            return f.signed ? Double(Int16(bitPattern: raw)) / divisor : Double(raw) / divisor
        }
    }

    /// Representação hexadecimal dos bytes (diagnóstico).
    public static func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}
