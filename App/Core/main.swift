import AppKit

// Ponto de entrada (ciclo de vida AppKit; conteúdos em SwiftUI).
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) {
        app.run()
    }
}
