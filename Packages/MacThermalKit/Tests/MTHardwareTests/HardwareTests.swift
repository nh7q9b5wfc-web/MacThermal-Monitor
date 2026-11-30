import Foundation
import Testing
@testable import MTHardware
import MTCore

@Suite("Descodificação SMC")
struct DecoderTests {
    @Test func fourCC() {
        #expect(FourCC.code("TC0P") == 0x5443_3050)
        #expect(FourCC.string(0x5443_3050) == "TC0P")
        #expect(FourCC.code("ui8") == FourCC.code("ui8 "))
        #expect(FourCC.string(FourCC.code("flt ")) == "flt ")
    }

    @Test func sp78() {
        #expect(SMCValueDecoder.decode(type: "sp78", bytes: [0x30, 0x80]) == 48.5)
        // Valor negativo (complemento para dois): 0xFF00 = -1.0
        #expect(SMCValueDecoder.decode(type: "sp78", bytes: [0xFF, 0x00]) == -1.0)
    }

    @Test func fpe2() {
        // 0x0FA0 / 4 = 1000 RPM
        #expect(SMCValueDecoder.decode(type: "fpe2", bytes: [0x0F, 0xA0]) == 1000)
        #expect(SMCValueDecoder.decode(type: "fpe2", bytes: [0x0F, 0xA1]) == 1000.25)
    }

    @Test func flt() {
        let v: Float32 = 41.25
        let bytes = withUnsafeBytes(of: v) { Array($0) }
        #expect(SMCValueDecoder.decode(type: "flt ", bytes: bytes) == 41.25)
        let nan = withUnsafeBytes(of: Float32.nan) { Array($0) }
        #expect(SMCValueDecoder.decode(type: "flt ", bytes: nan) == nil)
    }

    @Test func integers() {
        #expect(SMCValueDecoder.decode(type: "ui8 ", bytes: [5]) == 5)
        #expect(SMCValueDecoder.decode(type: "ui16", bytes: [0x96, 0x00]) == 38400)
        #expect(SMCValueDecoder.decode(type: "ui32", bytes: [0, 0, 0x06, 0xC0]) == 1728)
        #expect(SMCValueDecoder.decode(type: "si8 ", bytes: [0xFE]) == -2)
        #expect(SMCValueDecoder.decode(type: "si16", bytes: [0xFF, 0xFE]) == -2)
    }

    @Test func otherFixedPoint() {
        #expect(SMCValueDecoder.decode(type: "sp87", bytes: [0x01, 0x00]) == 2)
        #expect(SMCValueDecoder.decode(type: "fp88", bytes: [0x01, 0x80]) == 1.5)
    }

    @Test func unsupportedOrShort() {
        #expect(SMCValueDecoder.decode(type: "hex_", bytes: [1, 2]) == nil)
        #expect(SMCValueDecoder.decode(type: "{fds", bytes: Array(repeating: 0, count: 16)) == nil)
        #expect(SMCValueDecoder.decode(type: "sp78", bytes: [1]) == nil)
        #expect(SMCValueDecoder.decode(type: "flt ", bytes: [1, 2]) == nil)
        #expect(!SMCValueDecoder.isNumeric("hex_"))
        #expect(SMCValueDecoder.isNumeric("sp78"))
        #expect(SMCValueDecoder.isNumeric("flt "))
    }

    @Test func structLayoutMatchesKernel() {
        // A estrutura partilhada com o kernel tem de ter exatamente 80 bytes.
        #expect(MemoryLayout<SMCParamStruct>.stride == 80)
    }
}

@Suite("Hardware real (este computador)")
struct LiveHardwareTests {
    @Test func detectsHardware() {
        let p = HardwareDetector.detect()
        #expect(p.modelIdentifier != "?")
        #expect(p.memoryBytes > 0)
        #expect(p.physicalCores > 0)
        #expect(p.osVersion != "?")
        if p.architecture == .appleSilicon {
            #expect(p.appleSiliconChip != nil)
            #expect(p.performanceCores != nil)
        }
    }

    @Test func marketingFamilies() {
        #expect(HardwareDetector.marketingFamily(identifier: "MacBookPro16,1") == "MacBook Pro")
        #expect(HardwareDetector.marketingFamily(identifier: "MacBookAir10,1") == "MacBook Air")
        #expect(HardwareDetector.marketingFamily(identifier: "Macmini9,1") == "Mac mini")
        #expect(HardwareDetector.marketingFamily(identifier: "iMacPro1,1") == "iMac Pro")
        #expect(HardwareDetector.marketingFamily(identifier: "MacPro7,1") == "Mac Pro")
        #expect(HardwareDetector.marketingFamily(identifier: "Mac16,11") == "Mac")
    }

    @Test func smcOpensAndEnumerates() throws {
        let smc = SMCConnection()
        do { try smc.open() } catch {
            // Sem acesso ao SMC neste ambiente: o teste não se aplica.
            return
        }
        defer { smc.close() }
        let n = try smc.keyCount()
        #expect(n > 100)
        let first = try smc.key(at: 0)
        #expect(first.count == 4)
        #expect(throws: SMCError.self) { try smc.read("zzzz") }
    }
}
