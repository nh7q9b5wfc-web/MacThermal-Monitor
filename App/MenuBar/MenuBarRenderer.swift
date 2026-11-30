import AppKit
import MTCore

/// Segmento a desenhar na barra de menus.
struct MenuBarSegment: Equatable {
    var symbol: String?
    var name: String?
    var value: String
    /// Texto-modelo com a largura máxima esperada (evita variações de largura).
    var widthTemplate: String
    var level: ThermalLevel
    var accessibility: String
}

/// Desenha os indicadores numa imagem para o NSStatusItem.
///
/// - Algarismos de largura fixa e largura reservada por indicador (sem "saltos").
/// - Sem cores: imagem "template", adaptada automaticamente pelo macOS ao modo claro/escuro
///   e à cor da barra de menus.
/// - Com cores: os textos usam as cores dinâmicas do sistema resolvidas na aparência atual
///   da barra de menus; apenas os valores em aviso/alerta são coloridos.
enum MenuBarRenderer {
    static func render(segments: [MenuBarSegment], style: MenuBarStyle, showAppIcon: Bool,
                       separator: Bool, colored: Bool, appearance: NSAppearance,
                       height: CGFloat = NSStatusBar.system.thickness) -> NSImage {
        let appIcon = showAppIcon || segments.isEmpty
        let iconSize: CGFloat = 16
        let gap: CGFloat = style == .compact ? 6 : 5
        let baseSize = NSFont.menuBarFont(ofSize: 0).pointSize
        let valueFont = style == .compact
            ? NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
            : NSFont.monospacedDigitSystemFont(ofSize: baseSize, weight: .regular)
        let nameFont = style == .compact
            ? NSFont.systemFont(ofSize: 7.5, weight: .semibold)
            : NSFont.systemFont(ofSize: baseSize, weight: .medium)
        let symbolConfig = NSImage.SymbolConfiguration(pointSize: style == .compact ? 10 : baseSize - 1, weight: .regular)

        func width(_ s: String, _ f: NSFont) -> CGFloat {
            ceil((s as NSString).size(withAttributes: [.font: f]).width)
        }
        func symbolImage(_ name: String) -> NSImage? {
            NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(symbolConfig)
        }

        // Medição
        struct Layout { var symbol: NSImage?; var nameW: CGFloat; var valueW: CGFloat; var total: CGFloat }
        var layouts: [Layout] = []
        for s in segments {
            let sym = s.symbol.flatMap(symbolImage)
            let valueW = max(width(s.widthTemplate, valueFont), width(s.value, valueFont))
            let nameW = s.name.map { width($0, nameFont) } ?? 0
            let total: CGFloat
            if style == .compact {
                let top = (sym?.size.width ?? 0) + (sym != nil && nameW > 0 ? 2 : 0) + nameW
                total = max(top, valueW)
            } else {
                total = (sym.map { $0.size.width + 3 } ?? 0) + (nameW > 0 ? nameW + 4 : 0) + valueW
            }
            layouts.append(Layout(symbol: sym, nameW: nameW, valueW: valueW, total: total))
        }
        let sepW: CGFloat = (separator && style == .detailed && segments.count > 1) ? 9 : 0
        var totalWidth = layouts.reduce(0) { $0 + $1.total } + CGFloat(max(0, segments.count - 1)) * (gap + sepW)
        if appIcon { totalWidth += iconSize + (segments.isEmpty ? 0 : gap) }
        totalWidth = max(ceil(totalWidth), iconSize)

        let size = NSSize(width: totalWidth, height: height)
        let image = NSImage(size: size, flipped: false) { _ in
            appearance.performAsCurrentDrawingAppearance {
                // As cores "vibrant" da barra de menus usam modos de mistura que não funcionam num
                // bitmap; resolvem-se para sRGB concreto e a cor secundária deriva da principal.
                let resolvedLabel = NSColor.labelColor.usingColorSpace(.sRGB) ?? .white
                let primary: NSColor = colored ? resolvedLabel.withAlphaComponent(1) : .black
                let secondary: NSColor = colored ? resolvedLabel.withAlphaComponent(style == .compact ? 0.85 : 0.72) : .black
                var x: CGFloat = 0

                if appIcon, let icon = NSImage(named: "MenuBarIcon") {
                    let r = NSRect(x: x, y: (height - iconSize) / 2, width: iconSize, height: iconSize)
                    drawTinted(icon, in: r, color: primary)
                    x += iconSize + (segments.isEmpty ? 0 : gap)
                }

                for (i, (s, l)) in zip(segments, layouts).enumerated() {
                    let valueColor = colored ? (s.level.nsColor ?? primary) : primary
                    if style == .compact {
                        // Duas linhas calculadas a partir das métricas das fontes (sem sobreposição).
                        let nameLH = ceil(nameFont.ascender - nameFont.descender)
                        let valueLH = ceil(valueFont.ascender - valueFont.descender)
                        let block = nameLH + valueLH - 1
                        let bottom = max(0, floor((height - block) / 2))
                        let topY = bottom + valueLH - 1
                        var tx = x + (l.total - ((l.symbol?.size.width ?? 0) + (l.symbol != nil && l.nameW > 0 ? 2 : 0) + l.nameW)) / 2
                        if let sym = l.symbol {
                            let r = NSRect(x: tx, y: topY + (nameLH - sym.size.height) / 2, width: sym.size.width, height: sym.size.height)
                            drawTinted(sym, in: r, color: secondary)
                            tx += sym.size.width + 2
                        }
                        if let name = s.name {
                            (name as NSString).draw(at: NSPoint(x: tx, y: topY),
                                                    withAttributes: [.font: nameFont, .foregroundColor: secondary])
                        }
                        let hasTop = l.symbol != nil || s.name != nil
                        let vy: CGFloat = hasTop ? bottom : floor((height - valueLH) / 2)
                        let vx = x + l.total - width(s.value, valueFont) - (l.total - l.valueW) / 2
                        (s.value as NSString).draw(at: NSPoint(x: vx, y: vy),
                                                   withAttributes: [.font: valueFont, .foregroundColor: valueColor])
                    } else {
                        let textH = valueFont.ascender - valueFont.descender
                        let y = (height - textH) / 2 - valueFont.descender - (valueFont.ascender - valueFont.capHeight) / 2 + 1
                        let baselineY = y + valueFont.descender
                        if let sym = l.symbol {
                            let r = NSRect(x: x, y: (height - sym.size.height) / 2, width: sym.size.width, height: sym.size.height)
                            drawTinted(sym, in: r, color: secondary)
                            x += sym.size.width + 3
                        }
                        if let name = s.name {
                            (name as NSString).draw(at: NSPoint(x: x, y: baselineY),
                                                    withAttributes: [.font: nameFont, .foregroundColor: secondary])
                            x += l.nameW + 4
                        }
                        // Alinhado à direita dentro da largura reservada.
                        let vx = x + l.valueW - width(s.value, valueFont)
                        (s.value as NSString).draw(at: NSPoint(x: vx, y: baselineY),
                                                   withAttributes: [.font: valueFont, .foregroundColor: valueColor])
                        x += l.valueW
                    }
                    if style == .compact { x += l.total }
                    if i < segments.count - 1 {
                        x += gap / 2
                        if sepW > 0 {
                            let lineColor = colored ? resolvedLabel.withAlphaComponent(0.4) : NSColor.black.withAlphaComponent(0.35)
                            lineColor.setFill()
                            NSRect(x: x + sepW / 2 - 0.5, y: height * 0.25, width: 1, height: height * 0.5).fill()
                            x += sepW
                        }
                        x += gap / 2
                    }
                }
            }
            return true
        }
        image.isTemplate = !colored
        return image
    }

    private static func drawTinted(_ image: NSImage, in rect: NSRect, color: NSColor) {
        let tinted = NSImage(size: image.size, flipped: false) { r in
            image.draw(in: r)
            color.set()
            r.fill(using: .sourceAtop)
            return true
        }
        tinted.draw(in: rect)
    }
}
