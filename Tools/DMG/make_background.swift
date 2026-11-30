// Gera o fundo do DMG (640 × 400 pt, @1x e @2x) com instrução visual de instalação.
// Uso: swift Tools/DMG/make_background.swift <pasta-de-saída> <versão>
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let version = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "1.0.0"

func render(scale: CGFloat, name: String) {
    let w = 640 * scale, h = 400 * scale
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w), pixelsHigh: Int(h), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: 640, height: 400)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // Fundo: gradiente suave azul-grafite
    let g = NSGradient(colors: [NSColor(srgbRed: 0.93, green: 0.95, blue: 0.98, alpha: 1),
                                NSColor(srgbRed: 0.84, green: 0.88, blue: 0.94, alpha: 1)])!
    g.draw(in: NSRect(x: 0, y: 0, width: 640, height: 400), angle: -90)

    // Título
    let title = NSAttributedString(string: "MacThermal Monitor", attributes: [
        .font: NSFont.systemFont(ofSize: 26, weight: .bold),
        .foregroundColor: NSColor(srgbRed: 0.10, green: 0.17, blue: 0.27, alpha: 1)])
    title.draw(at: NSPoint(x: (640 - title.size().width) / 2, y: 336))
    let sub = NSAttributedString(string: "Versão \(version) · Universal (Apple Silicon e Intel)", attributes: [
        .font: NSFont.systemFont(ofSize: 13, weight: .medium),
        .foregroundColor: NSColor(srgbRed: 0.30, green: 0.37, blue: 0.47, alpha: 1)])
    sub.draw(at: NSPoint(x: (640 - sub.size().width) / 2, y: 314))

    // Seta da aplicação (x=170) para Aplicações (x=470), ao nível dos ícones (y≈190 a partir de baixo)
    ctx.setStrokeColor(NSColor(srgbRed: 0.18, green: 0.47, blue: 0.91, alpha: 0.9).cgColor)
    ctx.setLineWidth(5)
    ctx.setLineCap(.round)
    ctx.setLineDash(phase: 0, lengths: [2, 12])
    ctx.move(to: CGPoint(x: 248, y: 200))
    ctx.addLine(to: CGPoint(x: 380, y: 200))
    ctx.strokePath()
    ctx.setLineDash(phase: 0, lengths: [])
    ctx.setFillColor(NSColor(srgbRed: 0.18, green: 0.47, blue: 0.91, alpha: 0.9).cgColor)
    ctx.move(to: CGPoint(x: 396, y: 200))
    ctx.addLine(to: CGPoint(x: 376, y: 212))
    ctx.addLine(to: CGPoint(x: 376, y: 188))
    ctx.closePath()
    ctx.fillPath()

    // Instrução
    let p = NSMutableParagraphStyle()
    p.alignment = .center
    let hint = NSAttributedString(string: "Arraste o MacThermal Monitor para a pasta Aplicações para instalar.\nDrag MacThermal Monitor to the Applications folder to install.",
                                  attributes: [.font: NSFont.systemFont(ofSize: 12.5),
                                               .foregroundColor: NSColor(srgbRed: 0.25, green: 0.31, blue: 0.40, alpha: 1),
                                               .paragraphStyle: p])
    hint.draw(in: NSRect(x: 40, y: 48, width: 560, height: 40))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name)"))
}

render(scale: 1, name: "background.png")
render(scale: 2, name: "background@2x.png")
print("ok")
