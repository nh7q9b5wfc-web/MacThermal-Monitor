// Gera o ícone original do MacThermal Monitor (desenho vetorial em CoreGraphics).
// Uso: swift Tools/IconGenerator/make_icons.swift <pasta-de-saída>
// Produz: icon_1024.png (ícone da app) e menubar_18.png / menubar_36.png (glifo "template").

import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."

func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

func savePNG(_ size: Int, _ name: String, _ draw: (CGContext, CGFloat) -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    draw(ctx.cgContext, CGFloat(size))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name)"))
}

func linear(_ ctx: CGContext, _ colors: [NSColor], _ from: CGPoint, _ to: CGPoint) {
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors.map(\.cgColor) as CFArray, locations: nil)!
    ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

// MARK: Ícone da aplicação (1024 × 1024, grelha de ícones macOS: corpo de 824 px com margem de 100 px)

savePNG(1024, "icon_1024.png") { ctx, S in
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let radius: CGFloat = 186
    let bodyPath = CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Sombra projetada
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    ctx.addPath(bodyPath)
    ctx.setFillColor(color(0x0E1A2B).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Fundo: azul profundo → grafite
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    linear(ctx, [color(0x245A9C), color(0x163A66), color(0x1C2330)], CGPoint(x: 0, y: 924), CGPoint(x: 0, y: 100))

    // Linhas de ventilação discretas (arcos concêntricos)
    let center = CGPoint(x: 512, y: 540)
    ctx.setLineCap(.round)
    for (i, r) in [300.0, 360, 420].enumerated() {
        ctx.setStrokeColor(color(0x8EC5FF, 0.10 - CGFloat(i) * 0.025).cgColor)
        ctx.setLineWidth(14)
        for start in stride(from: 0.0, to: 360.0, by: 120.0) {
            let a0 = (start + Double(i) * 25) * .pi / 180
            ctx.addArc(center: center, radius: r, startAngle: a0, endAngle: a0 + 70 * .pi / 180, clockwise: false)
            ctx.strokePath()
        }
    }
    // Brilho superior
    linear(ctx, [NSColor.white.withAlphaComponent(0.16), NSColor.white.withAlphaComponent(0)],
           CGPoint(x: 0, y: 924), CGPoint(x: 0, y: 640))
    ctx.restoreGState()

    // Processador
    let chip = CGRect(x: 262, y: 290, width: 400, height: 400)
    // Pinos
    ctx.setFillColor(color(0xB8C4D6).cgColor)
    let pinW: CGFloat = 22, pinL: CGFloat = 46
    for i in 0..<6 {
        let off = chip.minX + 58 + CGFloat(i) * 57
        for rect in [CGRect(x: off - pinW / 2, y: chip.maxY - 6, width: pinW, height: pinL),
                     CGRect(x: off - pinW / 2, y: chip.minY - pinL + 6, width: pinW, height: pinL)] {
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil)); ctx.fillPath()
        }
        let offY = chip.minY + 58 + CGFloat(i) * 57
        for rect in [CGRect(x: chip.minX - pinL + 6, y: offY - pinW / 2, width: pinL, height: pinW),
                     CGRect(x: chip.maxX - 6, y: offY - pinW / 2, width: pinL, height: pinW)] {
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil)); ctx.fillPath()
        }
    }
    // Corpo do chip (grafite)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: NSColor.black.withAlphaComponent(0.45).cgColor)
    let chipPath = CGPath(roundedRect: chip, cornerWidth: 54, cornerHeight: 54, transform: nil)
    ctx.addPath(chipPath)
    ctx.setFillColor(color(0x2A3240).cgColor)
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(chipPath)
    ctx.clip()
    linear(ctx, [color(0x3A4456), color(0x222935)], CGPoint(x: 0, y: chip.maxY), CGPoint(x: 0, y: chip.minY))
    ctx.restoreGState()
    ctx.addPath(chipPath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
    ctx.setLineWidth(4)
    ctx.strokePath()

    // Die (azul) com grelha subtil
    let die = chip.insetBy(dx: 70, dy: 70)
    let diePath = CGPath(roundedRect: die, cornerWidth: 28, cornerHeight: 28, transform: nil)
    ctx.saveGState()
    ctx.addPath(diePath)
    ctx.clip()
    linear(ctx, [color(0x4FA3FF), color(0x1F5FC4)], CGPoint(x: die.minX, y: die.maxY), CGPoint(x: die.maxX, y: die.minY))
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.12).cgColor)
    ctx.setLineWidth(3)
    for i in 1..<4 {
        let x = die.minX + die.width * CGFloat(i) / 4
        let y = die.minY + die.height * CGFloat(i) / 4
        ctx.move(to: CGPoint(x: x, y: die.minY)); ctx.addLine(to: CGPoint(x: x, y: die.maxY))
        ctx.move(to: CGPoint(x: die.minX, y: y)); ctx.addLine(to: CGPoint(x: die.maxX, y: y))
    }
    ctx.strokePath()
    ctx.restoreGState()

    // Termómetro (apontamento térmico), sobreposto no canto inferior direito
    let tubeW: CGFloat = 96
    let tube = CGRect(x: 640, y: 250, width: tubeW, height: 420)
    let bulbC = CGPoint(x: tube.midX, y: 250)
    let bulbR: CGFloat = 92
    let outline = CGMutablePath()
    outline.addPath(CGPath(roundedRect: tube, cornerWidth: tubeW / 2, cornerHeight: tubeW / 2, transform: nil))
    outline.addEllipse(in: CGRect(x: bulbC.x - bulbR, y: bulbC.y - bulbR, width: bulbR * 2, height: bulbR * 2))
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 26, color: NSColor.black.withAlphaComponent(0.45).cgColor)
    ctx.addPath(outline)
    ctx.setFillColor(color(0xF4F7FB).cgColor)
    ctx.fillPath()
    ctx.restoreGState()
    // Líquido
    let inner = CGMutablePath()
    let innerTube = CGRect(x: tube.minX + 26, y: 250, width: tubeW - 52, height: 300)
    inner.addPath(CGPath(roundedRect: innerTube, cornerWidth: (tubeW - 52) / 2, cornerHeight: (tubeW - 52) / 2, transform: nil))
    inner.addEllipse(in: CGRect(x: bulbC.x - 64, y: bulbC.y - 64, width: 128, height: 128))
    ctx.saveGState()
    ctx.addPath(inner)
    ctx.clip()
    linear(ctx, [color(0xFFB347), color(0xFF6A3D), color(0xE8343A)], CGPoint(x: 0, y: 560), CGPoint(x: 0, y: 160))
    ctx.restoreGState()
    // Marcas da escala
    ctx.setStrokeColor(color(0x8A97AB).cgColor)
    ctx.setLineWidth(6)
    ctx.setLineCap(.round)
    for i in 0..<4 {
        let y = 420 + CGFloat(i) * 52
        ctx.move(to: CGPoint(x: tube.maxX - 22, y: y))
        ctx.addLine(to: CGPoint(x: tube.maxX - 8, y: y))
    }
    ctx.strokePath()
    // Reflexo
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.85).cgColor)
    ctx.setLineWidth(10)
    ctx.move(to: CGPoint(x: tube.minX + 18, y: 600)); ctx.addLine(to: CGPoint(x: tube.minX + 18, y: 380))
    ctx.strokePath()
}

// MARK: Glifo da barra de menus (template monocromático)

func menuGlyph(_ ctx: CGContext, _ S: CGFloat) {
    let u = S / 18
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.setStrokeColor(NSColor.black.cgColor)
    // Contorno do chip com pinos
    let chip = CGRect(x: 3.5 * u, y: 3.5 * u, width: 11 * u, height: 11 * u)
    ctx.setLineWidth(1.5 * u)
    ctx.addPath(CGPath(roundedRect: chip, cornerWidth: 2.4 * u, cornerHeight: 2.4 * u, transform: nil))
    ctx.strokePath()
    ctx.setLineWidth(1.2 * u)
    ctx.setLineCap(.round)
    for i in 0..<3 {
        let p = chip.minX + 3 * u + CGFloat(i) * 2.5 * u
        ctx.move(to: CGPoint(x: p, y: chip.maxY + 0.8 * u)); ctx.addLine(to: CGPoint(x: p, y: chip.maxY + 2.2 * u))
        ctx.move(to: CGPoint(x: p, y: chip.minY - 0.8 * u)); ctx.addLine(to: CGPoint(x: p, y: chip.minY - 2.2 * u))
        ctx.move(to: CGPoint(x: chip.minX - 0.8 * u, y: p)); ctx.addLine(to: CGPoint(x: chip.minX - 2.2 * u, y: p))
        ctx.move(to: CGPoint(x: chip.maxX + 0.8 * u, y: p)); ctx.addLine(to: CGPoint(x: chip.maxX + 2.2 * u, y: p))
    }
    ctx.strokePath()
    // Termómetro no centro
    let tube = CGRect(x: 8.1 * u, y: 7.2 * u, width: 1.8 * u, height: 5.0 * u)
    ctx.addPath(CGPath(roundedRect: tube, cornerWidth: 0.9 * u, cornerHeight: 0.9 * u, transform: nil))
    ctx.addEllipse(in: CGRect(x: 7.1 * u, y: 5.2 * u, width: 3.8 * u, height: 3.8 * u))
    ctx.fillPath()
}

savePNG(18, "menubar_18.png", menuGlyph)
savePNG(36, "menubar_36.png", menuGlyph)
print("ok")
