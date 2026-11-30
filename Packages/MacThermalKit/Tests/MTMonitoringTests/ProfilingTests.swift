import Foundation
import Testing
@testable import MTMonitoring
import MTHardware
import MTCore

@Suite("Perfil de custo por fornecedor", .serialized)
struct ProviderProfilingTests {
    @Test func costPerProvider() {
        let profile = HardwareDetector.detect()
        let smc = SMCConnection()
        let providers: [(String, TemperatureProvider)] = [
            ("smc", SMCTemperatureProvider(smc: smc)),
            ("hid", HIDTemperatureProvider(hid: HIDTemperatureSensors())),
            ("battery", BatteryTemperatureProvider()),
        ]
        for (name, p) in providers {
            let d = p.discover(profile: profile, options: MonitoringOptions())
            let t = DispatchTime.now().uptimeNanoseconds
            let c = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            for _ in 0..<10 { _ = p.read() }
            let ms = Double(DispatchTime.now().uptimeNanoseconds - t) / 1e7
            let cpu = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - c) / 1e7
            print("MEDIÇÃO: \(name): \(d.sensors.count) sensores, \(String(format: "%.2f", ms)) ms/leitura (CPU da thread: \(String(format: "%.2f", cpu)) ms)")
        }
        let fans = SMCFanProvider(smc: smc)
        _ = fans.discoverFans()
        let t = DispatchTime.now().uptimeNanoseconds
        for _ in 0..<10 { _ = fans.readFans() }
        print("MEDIÇÃO: fans: \(String(format: "%.2f", Double(DispatchTime.now().uptimeNanoseconds - t) / 1e7)) ms/leitura")
    }
}
