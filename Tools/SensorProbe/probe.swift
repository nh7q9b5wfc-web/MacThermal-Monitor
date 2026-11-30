import Foundation
import IOKit

// ---------- SMC ----------
struct KeyInfo { var dataSize: UInt32 = 0; var dataType: UInt32 = 0; var dataAttributes: UInt8 = 0 }
struct Vers { var major: UInt8 = 0, minor: UInt8 = 0, build: UInt8 = 0, reserved: UInt8 = 0; var release: UInt16 = 0 }
struct PLimit { var version: UInt16 = 0, length: UInt16 = 0; var cpu: UInt32 = 0, gpu: UInt32 = 0, mem: UInt32 = 0 }
struct SMCParam {
  var key: UInt32 = 0; var vers = Vers(); var pLimit = PLimit(); var keyInfo = KeyInfo()
  var padding: UInt16 = 0; var result: UInt8 = 0; var status: UInt8 = 0; var data8: UInt8 = 0; var data32: UInt32 = 0
  var bytes: (UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8,UInt8) = (0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0)
}
func fourCC(_ s: String) -> UInt32 { s.utf8.reduce(0) { ($0 << 8) | UInt32($1) } }
func str(_ v: UInt32) -> String { String(bytes: [UInt8(v>>24), UInt8((v>>16)&0xff), UInt8((v>>8)&0xff), UInt8(v&0xff)], encoding: .ascii) ?? "????" }
print("SMCParam stride:", MemoryLayout<SMCParam>.stride)
let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
var conn: io_connect_t = 0
print("svc", svc, "open:", IOServiceOpen(svc, mach_task_self_, 0, &conn))
func call(_ i: inout SMCParam) -> (kern_return_t, SMCParam) {
  var o = SMCParam(); var osz = MemoryLayout<SMCParam>.stride
  let r = IOConnectCallStructMethod(conn, 2, &i, MemoryLayout<SMCParam>.stride, &o, &osz); return (r, o)
}
func info(_ key: UInt32) -> KeyInfo? { var i = SMCParam(); i.key = key; i.data8 = 9; let (r,o) = call(&i); return (r == 0 && o.result == 0) ? o.keyInfo : nil }
func read(_ key: UInt32) -> (KeyInfo,[UInt8])? {
  guard let ki = info(key) else { return nil }
  var i = SMCParam(); i.key = key; i.keyInfo.dataSize = ki.dataSize; i.data8 = 5
  let (r,o) = call(&i); guard r == 0, o.result == 0 else { return nil }
  let b = withUnsafeBytes(of: o.bytes) { Array($0.prefix(Int(ki.dataSize))) }; return (ki,b)
}
func decode(_ t: String, _ b: [UInt8]) -> String {
  switch t {
  case "flt ": guard b.count >= 4 else { return "?" }; return String(format: "%.2f", b.withUnsafeBytes { $0.loadUnaligned(as: Float.self) })
  case "sp78": return String(format: "%.2f", Double(Int16(bitPattern: UInt16(b[0])<<8 | UInt16(b[1]))) / 256)
  case "fpe2": return String(format: "%.2f", Double(UInt16(b[0])<<8 | UInt16(b[1])) / 4)
  case "ui8 ": return "\(b[0])"
  case "ui16": return "\(UInt16(b[0])<<8 | UInt16(b[1]))"
  case "ui32": return "\(b.prefix(4).reduce(UInt32(0)){($0<<8)|UInt32($1)})"
  default: return b.map{String(format:"%02x",$0)}.joined()
  }
}
if let (_, b) = read(fourCC("#KEY")) {
  let n = b.prefix(4).reduce(UInt32(0)){($0<<8)|UInt32($1)}
  print("#KEY =", n)
  var temps: [String] = [], fans: [String] = []
  for idx in 0..<n {
    var i = SMCParam(); i.data8 = 8; i.data32 = idx; let (r,o) = call(&i); guard r == 0, o.result == 0 else { continue }
    let k = str(o.key)
    guard k.hasPrefix("T") || k.hasPrefix("F") else { continue }
    if let (ki,b) = read(o.key) { let t = str(ki.dataType); let line = "\(k) [\(t)] = \(decode(t,b))"; if k.hasPrefix("T") { temps.append(line) } else { fans.append(line) } }
  }
  print("== FAN keys (\(fans.count))"); fans.forEach { print($0) }
  print("== TEMP keys (\(temps.count))"); temps.forEach { print($0) }
}

// ---------- HID ----------
typealias CreateFn = @convention(c) (CFAllocator?) -> Unmanaged<AnyObject>?
typealias SetMatchFn = @convention(c) (AnyObject, CFDictionary) -> Int32
typealias CopySvcFn = @convention(c) (AnyObject) -> Unmanaged<CFArray>?
typealias CopyPropFn = @convention(c) (AnyObject, CFString) -> Unmanaged<AnyObject>?
typealias CopyEvFn = @convention(c) (AnyObject, Int64, Int32, Int64) -> Unmanaged<AnyObject>?
typealias FloatFn = @convention(c) (AnyObject, Int32) -> Double
let h = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
func sym<T>(_ n: String, _ t: T.Type) -> T? { dlsym(h, n).map { unsafeBitCast($0, to: T.self) } }
if let create = sym("IOHIDEventSystemClientCreate", CreateFn.self), let setM = sym("IOHIDEventSystemClientSetMatching", SetMatchFn.self),
   let copyS = sym("IOHIDEventSystemClientCopyServices", CopySvcFn.self), let copyP = sym("IOHIDServiceClientCopyProperty", CopyPropFn.self),
   let copyE = sym("IOHIDServiceClientCopyEvent", CopyEvFn.self), let getF = sym("IOHIDEventGetFloatValue", FloatFn.self),
   let client = create(kCFAllocatorDefault)?.takeRetainedValue() {
  _ = setM(client, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
  let svcs = (copyS(client)?.takeRetainedValue() as? [AnyObject]) ?? []
  print("== HID temperature services:", svcs.count)
  var out: [String] = []
  for s in svcs {
    let name = (copyP(s, "Product" as CFString)?.takeRetainedValue() as? String) ?? "?"
    if let ev = copyE(s, 15, 0, 0)?.takeRetainedValue() { out.append(String(format: "%@ = %.2f", name, getF(ev, 15 << 16))) } else { out.append("\(name) = nil") }
  }
  out.sorted().forEach { print($0) }
}
print("thermalState:", ProcessInfo.processInfo.thermalState.rawValue)
