# Arquitetura — MacThermal Monitor 1.0.0

## Visão geral

```
┌──────────────────────────── App (AppKit + SwiftUI, @MainActor) ────────────────────────────┐
│ AppDelegate ─ AppCoordinator ─┬─ SettingsStore (UserDefaults, JSON tolerante a campos)       │
│                               ├─ MonitorStore (ObservableObject; único ponto de dados)       │
│                               ├─ AlertCoordinator (UNUserNotificationCenter, som, avisos)    │
│                               ├─ HistoryController (persistência opcional)                   │
│                               ├─ StatusItemController (NSStatusItem + NSPopover)             │
│                               └─ Main/Settings WindowControllers (NSWindow + NSHostingController)
└──────────────────────────────────────────┬─────────────────────────────────────────────────┘
                                           │ AsyncStream<SamplerEvent>
┌──────────────────────────── MacThermalKit (Swift Package) ─────────────────────────────────┐
│ MTMonitoring: SensorSampler (actor) → MonitoringEngine → TemperatureProvider / FanProvider   │
│               SensorCatalog (M1–M5, Intel), DuplicateDetector, ReadingValidator              │
│ MTHardware:   SMCConnection (privado, só leitura) · HIDTemperatureSensors (privado, dlsym)   │
│               HardwareDetector (sysctl, IORegistry) · BatteryTemperatureReader · PowerSource │
│ MTHistory:    HistoryStore (buffers circulares 3 níveis) · HistoryPersistence · CSVExporter  │
│ MTAlerts:     AlertEvaluator (histerese, duração mínima, intervalo)                          │
│ MTCore:       modelos, unidades, formatação, localização do pacote                           │
└─────────────────────────────────────────────────────────────────────────────────────────────┘
```

## Padrão

**MVVM adaptado** com armazéns observáveis (`ObservableObject`) em vez de `@Observable`, para manter compatibilidade com macOS 13. As vistas SwiftUI são funções do estado dos armazéns; a lógica de domínio (motor, histórico, alertas) vive no pacote, sem dependência de UI, e é testada isoladamente.

## Correspondência com os módulos pedidos

| Módulo pedido | Implementação |
|---|---|
| App | `App/Core` (AppDelegate, AppCoordinator, main.swift, janelas) |
| Core | `MTCore` |
| Hardware Detection | `MTHardware/HardwareDetector.swift` |
| Sensor Providers | `MTMonitoring/Providers` (protocolos `TemperatureProvider`, `FanProvider`) |
| Intel Monitoring | `SensorCatalog.intel` + `SMCTemperatureProvider` (tipos `sp78`, `fpe2`) |
| Apple Silicon Monitoring | `SensorCatalog.appleSilicon(...)` + `HIDTemperatureProvider` |
| SMC Communication | `MTHardware/PrivateAPI/SMCConnection.swift`, `SMCValueDecoder.swift` |
| Fan Monitoring | `SMCFanProvider` |
| Thermal Monitoring | `ThermalPressure` (`ProcessInfo.thermalState`), `MonitoringEngine` |
| Data Storage | `HistoryPersistence`, `SettingsStore` |
| History | `MTHistory/HistoryStore.swift` |
| Menu Bar | `App/MenuBar` (StatusItemController, MenuBarRenderer, PopoverView) |
| Dashboard | `App/Dashboard` |
| Settings | `App/Settings` |
| Notifications | `App/Notifications`, `MTAlerts` |
| Diagnostics | `App/Diagnostics`, ferramenta `mtsensors` |
| Localization | `App/Localization/*.lproj`, `MTCore/Resources/*.lproj`, `Tools/Localization` |
| Tests | `Packages/MacThermalKit/Tests/*`, `Tests/AppTests` |
| Resources | `App/Resources/Assets.xcassets`, `Resources/Icons` |

## Fluxo de dados

1. `SensorSampler` (actor) executa um ciclo com `Task.sleep(for:tolerance:)` (tolerância de 10 % para coalescência de temporizadores).
2. Em cada ciclo, `MonitoringEngine.sample()`:
   - lê cada fornecedor (o IOHID no máximo a cada 10 s — ver PERFORMANCE_REPORT);
   - valida (intervalo físico, valor-sentinela de inatividade, limite mínimo de plausibilidade nos sensores de die);
   - marca leituras falhadas como **desatualizadas** (≤ janela) ou **falha de comunicação**;
   - calcula agregados (média/máximo por categoria), excluindo duplicados;
   - deteta perda de ligação e tenta recuperar com espera exponencial (2 s → 60 s).
3. A fotografia é escrita no `HistoryStore` (thread-safe) **fora da thread principal** e publicada por `AsyncStream`.
4. `MonitorStore` (@MainActor) publica a fotografia; a barra de menus redesenha apenas se o conteúdo mudou; os alertas são avaliados.
5. As vistas SwiftUI só existem enquanto a janela/painel está visível (o `NSHostingController` é libertado ao fechar).

## Decisões técnicas

| Decisão | Justificação |
|---|---|
| `NSStatusItem` em vez de `MenuBarExtra` | Indicadores múltiplos com cores, largura fixa e estilo compacto desenhados numa imagem; controlo do ciclo de vida do painel. |
| Ciclo de vida AppKit (`main.swift`) | Abrir preferências/janela de forma fiável em macOS 13–27 sem APIs privadas (`showSettingsWindow:`). |
| `LSUIElement = YES` + `setActivationPolicy` | Permite ocultar/mostrar o ícone do Dock em tempo real sem «piscar» no arranque. |
| Pacote Swift separado | Módulos testáveis com `swift test`, sem UI; interfaces privadas isoladas em `PrivateAPI/`. |
| `.strings` em vez de `.xcstrings` | Compilação determinística na linha de comandos; cobertura verificada por `xcodebuild -exportLocalizations` e testes. |
| Swift 6 (modo de linguagem 6), concorrência estrita | Ausência de *data races* verificada pelo compilador. |
| Sem dependências externas | Nenhuma biblioteca de terceiros incorporada. |

## Extensibilidade

- **Novo sensor/geração:** acrescentar entradas em `SensorCatalog` (ou regra em `classifyHID`); documentar em SENSOR_DATABASE.md.
- **Novo método de leitura:** implementar `TemperatureProvider` e acrescentá-lo em `MonitoringEngine.live(profile:)`.
- **Novo indicador:** caso em `Metric` + `MetricResolver`.
