import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private let model = Model()
    private lazy var updates = Updates { [weak self] in self?.quitting = true }
    private var window: NSWindow?
    private var quitting = false
    private var sigterm: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.mainMenu = makeMenu()
        _ = updates
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willPowerOffNotification, object: nil, queue: .main) { [weak self] _ in self?.quitting = true }

        // Ώστε ακόμα και ένα kill να επαναφέρει το Game Mode στο αυτόματο.
        signal(SIGTERM, SIG_IGN)
        sigterm = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        sigterm?.setEventHandler { [weak self] in self?.quitCompletely() }
        sigterm?.resume()

        if !launchedAtLogin { showWindow() }
    }

    private var launchedAtLogin: Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        return event?.eventID == AEEventID(kAEOpenApplication)
            && event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return false
    }

    func applicationDidBecomeActive(_ note: Notification) {
        if window != nil { model.refreshStatus() }
    }

    /// Το συνηθισμένο Quit (⌘Q ή από το Dock) στέλνει την εφαρμογή στο παρασκήνιο.
    /// Τερματίζει μόνο με το «Τερματισμός» ή όταν κλείνει ο Mac / γίνεται αποσύνδεση.
    func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let systemQuit = event?.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason)) != nil
        if quitting || systemQuit { return .terminateNow }
        window?.close()
        return .terminateCancel
    }

    func applicationWillTerminate(_ note: Notification) { model.shutDown() }

    func windowWillClose(_ note: Notification) {
        model.windowClosed()
        window?.contentViewController = nil
        window = nil
        NSApp.setActivationPolicy(.accessory)
    }

    private func showWindow() {
        quitting = false
        NSApp.setActivationPolicy(.regular)
        if window == nil {
            let host = NSHostingController(rootView: ContentView(model: model, updates: updates) { [weak self] in self?.quitCompletely() })
            host.sizingOptions = .preferredContentSize
            host.safeAreaRegions = []
            let window = NSWindow(contentViewController: host)
            window.title = "AirLatency"
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            // Κενή μπάρα εργαλείων: το macOS βάζει τα κουμπιά του παραθύρου πιο μέσα.
            window.toolbar = NSToolbar()
            window.toolbarStyle = .unified
            window.titlebarSeparatorStyle = .none
            window.isOpaque = false
            window.backgroundColor = .clear
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
        }
        model.windowShown()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quitCompletely() {
        quitting = true
        NSApp.terminate(nil)
    }

    @objc private func removeSetup() { model.setUp(false) }

    @objc private func checkForUpdates() { updates.check() }

    @objc private func toggleAutomaticUpdates() { updates.isAutomatic.toggle() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(removeSetup): return GameMode.isSetUp
        case #selector(checkForUpdates): return updates.canCheck
        case #selector(toggleAutomaticUpdates):
            item.state = updates.isAutomatic ? .on : .off
            return true
        default: return true
        }
    }

    private func makeMenu() -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: L("about"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: L("update"), action: #selector(checkForUpdates), keyEquivalent: "").target = self
        app.addItem(withTitle: L("update_auto"), action: #selector(toggleAutomaticUpdates), keyEquivalent: "").target = self
        app.addItem(.separator())
        app.addItem(withTitle: L("setup_remove"), action: #selector(removeSetup), keyEquivalent: "").target = self
        app.addItem(.separator())
        app.addItem(withTitle: L("hide"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(.separator())
        app.addItem(withTitle: L("background"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let quit = app.addItem(withTitle: L("quit"), action: #selector(quitCompletely), keyEquivalent: "q")
        quit.keyEquivalentModifierMask = [.command, .option]
        quit.target = self

        let window = NSMenu(title: L("window"))
        window.addItem(withTitle: L("close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: L("minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")

        let main = NSMenu()
        for menu in [app, window] {
            let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }
}
