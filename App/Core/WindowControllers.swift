import AppKit
import SwiftUI

/// Janela principal. O conteúdo SwiftUI é criado ao abrir e libertado ao fechar, para que não
/// haja atualizações gráficas quando a janela não está visível.
@MainActor
final class MainWindowController: NSObject, NSWindowDelegate {
    private let coordinator: AppCoordinator
    private var window: NSWindow?

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 700),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "MacThermal Monitor"
            w.isReleasedWhenClosed = false
            w.minSize = NSSize(width: 760, height: 520)
            w.titlebarAppearsTransparent = false
            w.toolbarStyle = .unified
            w.setFrameAutosaveName("MacThermalMonitor.MainWindow")
            if !w.setFrameUsingName("MacThermalMonitor.MainWindow") { w.center() }
            w.delegate = self
            window = w
        }
        if window?.contentViewController == nil {
            let root = MainView()
                .environmentObject(coordinator)
                .environmentObject(coordinator.monitor)
                .environmentObject(coordinator.settingsStore)
                .environmentObject(coordinator.alerts)
                .environmentObject(coordinator.historyController)
            let hosting = NSHostingController(rootView: root)
            hosting.sizingOptions = []
            let frame = window!.frame
            window?.contentViewController = hosting
            window?.setFrame(frame, display: false)
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        // Liberta a hierarquia SwiftUI.
        DispatchQueue.main.async { [weak self] in self?.window?.contentViewController = nil }
    }
}

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let coordinator: AppCoordinator
    private var window: NSWindow?

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 560),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable],
                             backing: .buffered, defer: false)
            w.title = String(localized: "MacThermal Monitor Settings")
            w.isReleasedWhenClosed = false
            w.minSize = NSSize(width: 640, height: 460)
            w.setFrameAutosaveName("MacThermalMonitor.SettingsWindow")
            if !w.setFrameUsingName("MacThermalMonitor.SettingsWindow") { w.center() }
            w.delegate = self
            window = w
        }
        if window?.contentViewController == nil {
            let root = SettingsView()
                .environmentObject(coordinator)
                .environmentObject(coordinator.monitor)
                .environmentObject(coordinator.settingsStore)
                .environmentObject(coordinator.alerts)
                .environmentObject(coordinator.historyController)
            let hosting = NSHostingController(rootView: root)
            hosting.sizingOptions = []
            let frame = window!.frame
            window?.contentViewController = hosting
            window?.setFrame(frame, display: false)
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in self?.window?.contentViewController = nil }
    }
}
