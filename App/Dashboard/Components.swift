import SwiftUI
import Charts
import MTCore
import MTHistory

// MARK: - Superfícies

/// Fundo de cartão: Liquid Glass no macOS 26+, material translúcido nas versões anteriores.
struct CardBackground: ViewModifier {
    var cornerRadius: CGFloat = 14
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            content
                .background(shape.fill(.background.opacity(0.35)))
                .glassEffect(.regular, in: shape)
                .overlay(shape.strokeBorder(.separator.opacity(contrast == .increased ? 1 : 0.0)))
        } else {
            content
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.separator.opacity(contrast == .increased ? 1 : 0.5), lineWidth: 0.5))
        }
    }
}

extension View {
    func card(cornerRadius: CGFloat = 14) -> some View { modifier(CardBackground(cornerRadius: cornerRadius)) }

    /// `onChange` compatível com macOS 13 e sem avisos de API obsoleta no macOS 14+.
    @ViewBuilder
    func onChangeCompat<V: Equatable>(of value: V, perform: @escaping (V) -> Void) -> some View {
        if #available(macOS 14.0, *) {
            onChange(of: value) { _, new in perform(new) }
        } else {
            onChange(of: value, perform: perform)
        }
    }
}

// MARK: - Estados vazios (compatível com macOS 13)

struct EmptyStateView: View {
    var symbol: String
    var title: LocalizedStringKey
    var message: LocalizedStringKey?

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.secondary)
            Text(title).font(.headline)
            if let message {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Distintivos

struct ThermalStateBadge: View {
    var pressure: ThermalPressure
    var compact = false

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(pressure.color).frame(width: 7, height: 7)
            Text(pressure.localizedName)
                .font(compact ? .caption.weight(.medium) : .callout.weight(.medium))
        }
        .padding(.horizontal, compact ? 7 : 9)
        .padding(.vertical, compact ? 3 : 4)
        .background(pressure.color.opacity(0.15), in: Capsule())
        .help(pressure.localizedDescription)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Thermal state: \(pressure.localizedName)"))
    }
}

/// Distintivo "Média" / "Máximo" / "Medido".
struct AggregationBadge: View {
    var aggregation: Aggregation
    var body: some View {
        if aggregation != .measured {
            Text(aggregation.localizedName)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Color.accentColor.opacity(0.15), in: Capsule())
                .foregroundStyle(Color.accentColor)
        }
    }
}

struct StatusBadge: View {
    var status: ReadingStatus
    var body: some View {
        if status != .ok {
            Label(status.localizedName, systemImage: symbol)
                .labelStyle(.titleAndIcon)
                .font(.caption2)
                .foregroundStyle(color)
        }
    }
    private var symbol: String {
        switch status {
        case .ok: return "checkmark.circle"
        case .unavailable: return "moon.zzz"
        case .invalid: return "exclamationmark.triangle"
        case .stale: return "clock.arrow.circlepath"
        case .communicationError: return "bolt.horizontal.circle"
        }
    }
    private var color: Color {
        switch status {
        case .ok: return .green
        case .unavailable: return .secondary
        case .invalid, .communicationError: return .red
        case .stale: return .orange
        }
    }
}

// MARK: - Gráficos

/// Ponto de gráfico com segmento (para representar períodos sem dados como quebras).
struct ChartPoint: Identifiable {
    var id: Int
    var series: String
    var segment: Int
    var date: Date
    var value: Double
}

enum ChartData {
    /// Converte pontos (com nil = sem dados) em segmentos contínuos.
    static func points(_ history: [HistoryPoint], series: String, transform: (Double) -> Double = { $0 }) -> [ChartPoint] {
        var out: [ChartPoint] = []
        out.reserveCapacity(history.count)
        var seg = 0
        var wasGap = false
        for (i, p) in history.enumerated() {
            guard let v = p.value else {
                if !wasGap { seg += 1 }
                wasGap = true
                continue
            }
            wasGap = false
            out.append(ChartPoint(id: i, series: series, segment: seg, date: p.date, value: transform(v)))
        }
        return out
    }
}

/// Mini-gráfico de evolução (últimos minutos).
struct Sparkline: View {
    var points: [ChartPoint]
    var color: Color = .accentColor

    var body: some View {
        if points.count < 2 {
            Rectangle().fill(.clear)
        } else {
            let lo = points.map(\.value).min() ?? 0
            let hi = points.map(\.value).max() ?? 1
            let pad = max((hi - lo) * 0.2, 1)
            Chart(points) { p in
                AreaMark(x: .value("t", p.date), yStart: .value("min", lo - pad), yEnd: .value("v", p.value),
                         series: .value("s", "\(p.segment)"))
                    .foregroundStyle(LinearGradient(colors: [color.opacity(0.25), color.opacity(0.02)],
                                                    startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("t", p.date), y: .value("v", p.value), series: .value("s", "\(p.segment)"))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                    .interpolationMethod(.monotone)
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: (lo - pad)...(hi + pad))
            .chartLegend(.hidden)
            .accessibilityHidden(true)
        }
    }
}

/// Barra de progresso simples (percentagem da velocidade máxima das ventoinhas).
struct LevelBar: View {
    var fraction: Double
    var color: Color = .accentColor

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(color.gradient)
                    .frame(width: max(4, g.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

// MARK: - Texto de valor

struct ValueText: View {
    var text: String
    var size: CGFloat = 28
    var color: Color = .primary

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

/// Utilitários de formatação de datas.
enum TimeText {
    static func time(_ d: Date) -> String {
        d.formatted(date: .omitted, time: .standard)
    }
}

/// Mini-gráfico que só volta a ser calculado e desenhado quando muda a "época" (por omissão,
/// a cada 10 s). Os valores numéricos continuam a atualizar em cada recolha; os gráficos de
/// tendência não precisam dessa frequência — reduz o custo de CPU com a janela aberta.
struct ThrottledSparkline: View, Equatable {
    let id: SensorID
    let range: TimeInterval
    let maxPoints: Int
    let unit: TemperatureUnit
    let isTemperature: Bool
    let epoch: Int
    let colorValue: Double?
    let history: HistoryStore

    static func epoch(for date: Date, every seconds: TimeInterval = 10) -> Int {
        Int(date.timeIntervalSince1970 / seconds)
    }

    nonisolated static func == (l: ThrottledSparkline, r: ThrottledSparkline) -> Bool {
        l.id == r.id && l.epoch == r.epoch && l.unit == r.unit && l.range == r.range
    }

    var body: some View {
        let u = unit
        let temp = isTemperature
        let pts = ChartData.points(history.series(id, range: range, maxPoints: maxPoints), series: "s",
                                   transform: { temp ? u.convert(fromCelsius: $0) : $0 })
        Sparkline(points: pts, color: temp ? TemperatureTint.color(colorValue) : .accentColor)
    }
}

/// Nota sob um valor quando este não é uma leitura atual:
/// - desatualizado: mostra a hora da última leitura real (ex.: GPU desligada em repouso);
/// - inativo: o componente está em repouso e os sensores não estão a medir.
struct ReadingNote: View {
    var reading: SensorReading?
    var compact = false

    var body: some View {
        switch reading?.status {
        case .stale?:
            Text("Last reading at \(TimeText.time(reading!.timestamp))")
                .font(compact ? .caption2 : .caption)
                .foregroundStyle(.secondary)
                .help(Text("The sensors of this component are not reporting right now (for example, the GPU switches off when idle). The last real reading is shown."))
        case .unavailable?:
            Text("Idle — sensors inactive")
                .font(compact ? .caption2 : .caption)
                .foregroundStyle(.secondary)
                .help(Text("The component is idle and its sensors are not measuring (for example, the GPU or performance cores switched off)."))
        default:
            EmptyView()
        }
    }
}
