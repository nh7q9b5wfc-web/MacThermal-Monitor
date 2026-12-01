import AppKit
import os
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var coordinator: AppCoordinator!
    private var statusItem: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        coordinator = AppCoordinator()
        let settings = coordinator.settingsStore.settings
        coordinator.applyAppearance(settings.appearance)
        NSApp.setActivationPolicy(settings.showDockIcon ? .regular : .accessory)
        NSApp.mainMenu = MainMenuBuilder.build(target: self)

        coordinator.start()
        let item = StatusItemController(coordinator: coordinator)
        statusItem = item
        coordinator.statusItem = item

        registerSleepWake()

        if settings.openMainWindowAtLaunch && !launchedAsLoginItem() {
            coordinator.showMainWindow()
            NSApp.activate(ignoringOtherApps: true)
        }

        // Argumentos de QA (verificação visual automatizada); sem efeito em utilização normal.
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--qa-show-popover") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { item.showPopover() }
        }
        if let i = args.firstIndex(of: "--qa-show-settings") {
            let tab = args.indices.contains(i + 1) ? SettingsTab(rawValue: args[i + 1]) : nil
            coordinator.showSettings(tab: tab)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { coordinator.showMainWindow() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.historyController.saveNow()
        coordinator.monitor.stop()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    // MARK: Repouso / despertar

    private func registerSleepWake() {
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Logger(subsystem: "pt.macthermalmonitor", category: "app").notice("Repouso do sistema: recolha suspensa")
            MainActor.assumeIsolated {
                self?.coordinator.historyController.saveIfNeeded()
                self?.coordinator.monitor.pause()
            }
        }
        nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Logger(subsystem: "pt.macthermalmonitor", category: "app").notice("Despertar do sistema: recolha retomada")
            MainActor.assumeIsolated { self?.coordinator.monitor.resume() }
        }
        // Alterações de monitores: força o redesenho da barra de menus.
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.statusItem?.refresh(force: true) }
        }
    }

    private func launchedAsLoginItem() -> Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
        return event.eventID == kAEOpenApplication
            && event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    // MARK: Ações de menu

    @objc func showMainWindow(_ sender: Any?) { coordinator.showMainWindow() }
    @objc func showSettings(_ sender: Any?) { coordinator.showSettings() }
    @objc func exportCSV(_ sender: Any?) { coordinator.exportCSV() }
    @objc func exportDiagnostics(_ sender: Any?) { coordinator.exportDiagnostics() }
    @objc func showAbout(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: NSAttributedString(string: String(localized: "Read-only thermal monitoring. No data leaves this Mac."),
                                         attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]),
        ])
    }
    @objc func openHelp(_ sender: Any?) {
        if let url = Bundle.main.url(forResource: "USER_GUIDE", withExtension: "md") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Menu principal construído programaticamente (aplicação sem storyboard).
enum MainMenuBuilder {
    @MainActor
    static func build(target: AppDelegate) -> NSMenu {
        let main = NSMenu()
        let appName = "MacThermal Monitor"

        // Aplicação
        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: appName)
        appMenu.addItem(item(String(localized: "About \(appName)"), #selector(AppDelegate.showAbout(_:)), "", target))
        appMenu.addItem(.separator())
        appMenu.addItem(item(String(localized: "Settings…"), #selector(AppDelegate.showSettings(_:)), ",", target))
        appMenu.addItem(.separator())
        let services = NSMenuItem(title: String(localized: "Services"), action: nil, keyEquivalent: "")
        let servicesMenu = NSMenu()
        services.submenu = servicesMenu
        NSApp.servicesMenu = servicesMenu
        appMenu.addItem(services)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: String(localized: "Hide \(appName)"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: String(localized: "Hide Others"), action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: String(localized: "Show All"), action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: String(localized: "Quit \(appName)"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        // Ficheiro
        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: String(localized: "File"))
        fileMenu.addItem(item(String(localized: "Export Data (CSV)…"), #selector(AppDelegate.exportCSV(_:)), "e", target))
        fileMenu.addItem(item(String(localized: "Export Diagnostic Report…"), #selector(AppDelegate.exportDiagnostics(_:)), "", target))
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: String(localized: "Close Window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileItem.submenu = fileMenu
        main.addItem(fileItem)

        // Edição (copiar texto, campos de pesquisa)
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: String(localized: "Edit"))
        editMenu.addItem(withTitle: String(localized: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: String(localized: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: String(localized: "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        main.addItem(editItem)

        // Janela
        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: String(localized: "Window"))
        windowMenu.addItem(item(String(localized: "MacThermal Monitor Window"), #selector(AppDelegate.showMainWindow(_:)), "0", target))
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: String(localized: "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: String(localized: "Zoom"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowItem.submenu = windowMenu
        NSApp.windowsMenu = windowMenu
        main.addItem(windowItem)

        // Ajuda
        let helpItem = NSMenuItem()
        let helpMenu = NSMenu(title: String(localized: "Help"))
        helpMenu.addItem(item(String(localized: "MacThermal Monitor User Guide"), #selector(AppDelegate.openHelp(_:)), "?", target))
        helpItem.submenu = helpMenu
        NSApp.helpMenu = helpMenu
        main.addItem(helpItem)
        return main
    }

    @MainActor
    private static func item(_ title: String, _ action: Selector, _ key: String, _ target: AnyObject) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = target
        return i
    }
}
