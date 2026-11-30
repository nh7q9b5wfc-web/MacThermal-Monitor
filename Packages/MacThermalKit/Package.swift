// swift-tools-version: 6.0
// MacThermalKit — núcleo reutilizável do MacThermal Monitor.
// Todos os módulos são exclusivamente de LEITURA: nenhum código escreve no SMC
// nem altera o comportamento térmico do computador.

import PackageDescription

let package = Package(
    name: "MacThermalKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "MTCore", targets: ["MTCore"]),
        .library(name: "MTHardware", targets: ["MTHardware"]),
        .library(name: "MTMonitoring", targets: ["MTMonitoring"]),
        .library(name: "MTHistory", targets: ["MTHistory"]),
        .library(name: "MTAlerts", targets: ["MTAlerts"]),
        .executable(name: "mtsensors", targets: ["mtsensors"]),
    ],
    targets: [
        // Modelos, unidades, formatação e localização partilhada.
        .target(
            name: "MTCore",
            resources: [.process("Resources")]
        ),
        // Comunicação com o hardware: SMC, IOHID (privado, isolado), IORegistry, sysctl.
        .target(
            name: "MTHardware",
            dependencies: ["MTCore"],
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        // Catálogo de sensores, fornecedores, motor de recolha e agregação.
        .target(
            name: "MTMonitoring",
            dependencies: ["MTCore", "MTHardware"]
        ),
        // Histórico em buffers circulares, agregação temporal, persistência e CSV.
        .target(
            name: "MTHistory",
            dependencies: ["MTCore"]
        ),
        // Avaliação de alertas com histerese, duração mínima e intervalo entre avisos.
        .target(
            name: "MTAlerts",
            dependencies: ["MTCore"]
        ),
        // Ferramenta de diagnóstico em linha de comandos (só leitura).
        .executableTarget(
            name: "mtsensors",
            dependencies: ["MTCore", "MTHardware", "MTMonitoring"]
        ),
        .testTarget(name: "MTCoreTests", dependencies: ["MTCore"]),
        .testTarget(name: "MTHardwareTests", dependencies: ["MTHardware"]),
        .testTarget(name: "MTMonitoringTests", dependencies: ["MTMonitoring"]),
        .testTarget(name: "MTHistoryTests", dependencies: ["MTHistory"]),
        .testTarget(name: "MTAlertsTests", dependencies: ["MTAlerts"]),
    ],
    swiftLanguageModes: [.v6]
)
