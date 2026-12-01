import Foundation
import MTCore

/// Eventos publicados pelo recolhedor.
public enum SamplerEvent: Sendable {
    case inventory(SensorInventory)
    case snapshot(MonitorSnapshot)
}

/// Recolhedor único partilhado por todos os módulos (janela, barra de menus, histórico, alertas).
///
/// - Executa fora da thread principal (actor).
/// - Usa `Task.sleep` com tolerância (~10 %) para permitir a coalescência de temporizadores
///   pelo sistema e reduzir o consumo energético.
/// - Pode ser suspenso (repouso do Mac) e retomado (despertar).
public actor SensorSampler {
    public nonisolated let events: AsyncStream<SamplerEvent>
    private let continuation: AsyncStream<SamplerEvent>.Continuation
    private let engine: MonitoringEngine
    private let sink: (@Sendable (MonitorSnapshot) -> Void)?

    private var interval: TimeInterval = 2
    private var options = MonitoringOptions()
    private var loop: Task<Void, Never>?
    private var discovered = false

    /// - Parameters:
    ///   - makeEngine: fábrica do motor (executada no contexto do actor).
    ///   - sink: recetor síncrono de cada fotografia (ex.: histórico), chamado fora da thread principal.
    public init(makeEngine: @Sendable () -> MonitoringEngine, sink: (@Sendable (MonitorSnapshot) -> Void)? = nil) {
        engine = makeEngine()
        self.sink = sink
        (events, continuation) = AsyncStream.makeStream(of: SamplerEvent.self, bufferingPolicy: .bufferingNewest(8))
    }

    public var isRunning: Bool { loop != nil }

    public func start(interval: TimeInterval, options: MonitoringOptions) {
        self.interval = max(0.5, interval)
        if !discovered || options != self.options {
            self.options = options
            continuation.yield(.inventory(engine.discover(options: options)))
            discovered = true
        }
        restartLoop()
    }

    public func setInterval(_ seconds: TimeInterval) {
        let v = max(0.5, seconds)
        guard v != interval else { return }
        interval = v
        engine.staleWindow = max(10, v * 3)
        if loop != nil { restartLoop() }
    }

    public func setOptions(_ o: MonitoringOptions) {
        guard o != options else { return }
        options = o
        continuation.yield(.inventory(engine.discover(options: o)))
    }

    /// Repete a descoberta (ex.: após despertar).
    public func rediscover() {
        continuation.yield(.inventory(engine.discover(options: options)))
    }

    public func pause() {
        loop?.cancel()
        loop = nil
        lastTick = nil
    }

    public func resume() {
        guard loop == nil else { return }
        restartLoop()
    }

    /// Recolha imediata (fora do ciclo).
    public func sampleNow() {
        tick()
    }

    public func stop() {
        pause()
        continuation.finish()
    }

    private func restartLoop() {
        loop?.cancel()
        engine.staleWindow = max(10, interval * 3)
        loop = Task { [weak self] in
            // Agendamento por prazo absoluto: a duração da recolha não se acumula no período.
            let clock = ContinuousClock()
            var deadline = clock.now
            while !Task.isCancelled {
                guard let self else { return }
                await self.tick()
                let i = await self.interval
                deadline = deadline.advanced(by: .seconds(i))
                if deadline < clock.now { deadline = clock.now.advanced(by: .seconds(i)) }
                try? await Task.sleep(until: deadline, tolerance: .seconds(i * 0.1), clock: clock)
            }
        }
    }

    private var lastTick: ContinuousClock.Instant?

    private func tick() {
        // Deteta atrasos do temporizador (ex.: App Nap, sistema sobrecarregado).
        let nowInstant = ContinuousClock.now
        if let last = lastTick {
            let gap = (nowInstant - last) / .seconds(1)
            if gap > interval * 2.5 { engineLog.notice("Recolha atrasada: \(String(format: "%.1f", gap), privacy: .public) s (intervalo \(String(format: "%.1f", self.interval), privacy: .public) s)") }
        }
        lastTick = nowInstant
        let result = engine.sample()
        if result.inventoryChanged { continuation.yield(.inventory(engine.inventory)) }
        sink?(result.snapshot)
        continuation.yield(.snapshot(result.snapshot))
    }
}
