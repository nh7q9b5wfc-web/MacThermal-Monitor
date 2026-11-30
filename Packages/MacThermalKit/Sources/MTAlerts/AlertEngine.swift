import Foundation
import MTCore

/// Regra de alerta para um valor (temperatura em °C).
///
/// Os limites sugeridos são apenas pontos de partida configuráveis — NÃO são especificações
/// oficiais da Apple nem limites universais aplicáveis a todos os computadores.
public struct AlertRule: Codable, Hashable, Sendable, Identifiable {
    /// Identificador do valor vigiado (ex.: "metric.cpu" ou um SensorID).
    public var id: String
    public var enabled: Bool
    /// Limite em °C.
    public var threshold: Double
    /// O alerta só termina quando o valor desce abaixo de `threshold - hysteresis`.
    public var hysteresis: Double
    /// Tempo mínimo acima do limite antes de alertar (segundos).
    public var minimumDuration: TimeInterval

    public init(id: String, enabled: Bool = false, threshold: Double, hysteresis: Double = 5,
                minimumDuration: TimeInterval = 10) {
        self.id = id
        self.enabled = enabled
        self.threshold = threshold
        self.hysteresis = hysteresis
        self.minimumDuration = minimumDuration
    }
}

public enum AlertPhase: String, Sendable, Codable {
    case normal
    /// Acima do limite há menos de `minimumDuration`.
    case pending
    /// Alerta ativo.
    case active
}

public struct AlertState: Sendable, Equatable {
    public var phase: AlertPhase = .normal
    public var since: Date?
    public var lastNotified: Date?
    public var peak: Double?
    public init() {}
}

/// Evento a comunicar ao utilizador.
public struct AlertEvent: Sendable, Equatable {
    public enum Kind: String, Sendable { case triggered, reminder, cleared }
    public var ruleID: String
    public var kind: Kind
    public var value: Double
    public var threshold: Double
    public var date: Date
}

/// Avaliador de alertas com histerese, duração mínima e intervalo mínimo entre notificações.
/// Puramente lógico: não toca no hardware.
public struct AlertEvaluator: Sendable {
    /// Intervalo mínimo entre notificações repetidas do mesmo alerta ativo (0 = nunca repetir).
    public var renotifyInterval: TimeInterval
    public private(set) var states: [String: AlertState] = [:]

    public init(renotifyInterval: TimeInterval = 600) {
        self.renotifyInterval = renotifyInterval
    }

    public func state(_ id: String) -> AlertState { states[id] ?? AlertState() }

    public var activeRuleIDs: [String] { states.filter { $0.value.phase == .active }.map(\.key).sorted() }

    /// Avalia um valor. Valores ausentes não alteram o estado (evita falsos "fim de alerta").
    public mutating func evaluate(rule: AlertRule, value: Double?, now: Date) -> AlertEvent? {
        guard rule.enabled else {
            states[rule.id] = nil
            return nil
        }
        guard let v = value, v.isFinite else { return nil }
        var s = states[rule.id] ?? AlertState()
        defer { states[rule.id] = s }

        switch s.phase {
        case .normal:
            if v >= rule.threshold {
                s.phase = .pending
                s.since = now
                s.peak = v
                if rule.minimumDuration <= 0 { return activate(&s, rule: rule, value: v, now: now) }
            }
        case .pending:
            if v < rule.threshold {
                s = AlertState()
            } else {
                s.peak = max(s.peak ?? v, v)
                if let since = s.since, now.timeIntervalSince(since) >= rule.minimumDuration {
                    return activate(&s, rule: rule, value: v, now: now)
                }
            }
        case .active:
            s.peak = max(s.peak ?? v, v)
            if v < rule.threshold - rule.hysteresis {
                let notified = s.lastNotified
                s = AlertState()
                s.lastNotified = notified
                return AlertEvent(ruleID: rule.id, kind: .cleared, value: v, threshold: rule.threshold, date: now)
            }
            if renotifyInterval > 0, let last = s.lastNotified, now.timeIntervalSince(last) >= renotifyInterval {
                s.lastNotified = now
                return AlertEvent(ruleID: rule.id, kind: .reminder, value: v, threshold: rule.threshold, date: now)
            }
        }
        return nil
    }

    private func activate(_ s: inout AlertState, rule: AlertRule, value: Double, now: Date) -> AlertEvent? {
        s.phase = .active
        // Respeita o intervalo mínimo também entre ativações sucessivas (oscilação em torno do limite).
        if let last = s.lastNotified, renotifyInterval > 0, now.timeIntervalSince(last) < renotifyInterval {
            return nil
        }
        s.lastNotified = now
        return AlertEvent(ruleID: rule.id, kind: .triggered, value: value, threshold: rule.threshold, date: now)
    }

    public mutating func reset() { states.removeAll() }
}
