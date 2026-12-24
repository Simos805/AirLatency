import AppKit
import CoreAudio
import ServiceManagement

struct WatchedApp: Identifiable {
    let id: String
    let name: String
    let icon: NSImage

    init(id: String) {
        self.id = id
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            name = Self.name(of: url)
            icon = NSWorkspace.shared.icon(forFile: url.path)
        } else {
            name = id
            icon = NSWorkspace.shared.icon(for: .applicationBundle)
        }
    }

    static func name(of url: URL) -> String {
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }
}

final class Model: ObservableObject {
    // Ρυθμίσεις
    @Published private(set) var manualOn = false
    @Published private(set) var autoOn: Bool
    @Published private(set) var keepAliveOn: Bool
    @Published private(set) var watchedIDs: [String]
    /// Οι συσκευές ήχου του keep alive: αναγνωριστικό και όνομα, ώστε να φαίνονται και αποσυνδεδεμένες.
    @Published private(set) var keepDevices: [String: String]

    // Κατάσταση, ενημερώνεται μόνο όσο φαίνεται το παράθυρο
    @Published private(set) var gameModeOn: Bool?
    @Published private(set) var activeWatchedIDs: Set<String> = []
    @Published private(set) var output: AudioOutput?
    @Published private(set) var outputs: [AudioOutput] = []
    @Published private(set) var latency: Int?
    @Published private(set) var loginItem = SMAppService.Status.notRegistered

    @Published private(set) var isReady = GameMode.isReady
    private let defaults = UserDefaults.standard
    private let bluetooth = BluetoothLatency()
    private let keepAlive = KeepAlive()
    private var observingOutput = false
    private var appliedOn: Bool?
    private var visible = false

    /// Καλείται όταν η εφαρμογή δεν κάνει τίποτα που θα διέκοπτε μια επανεκκίνηση.
    var onIdle: () -> Void = {}
    var isIdle: Bool { !visible && appliedOn != true && keepAlive.device == nil }
    private lazy var outputListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        guard let self, self.observingOutput else { return }
        self.output = AudioOutput.current()
        if self.visible { self.outputs = AudioOutput.all() }
        self.apply()
    }

    init() {
        autoOn = defaults.bool(forKey: "autoEnabled")
        keepAliveOn = defaults.bool(forKey: "keepAliveEnabled")
        watchedIDs = defaults.stringArray(forKey: "watchedApps") ?? ["com.apple.FinalCutApp"]
        keepDevices = defaults.dictionary(forKey: "keepAliveDevices") as? [String: String] ?? [AudioOutput.airPodsKey: ""]
        bluetooth.onChange = { [weak self] in self?.latency = $0 }
        GameMode.observe { [weak self] in
            guard let self, self.visible else { return }
            self.refreshStatus()
            self.bluetooth.verifySoon()
        }
        // Το σύστημα ξυπνάει την εφαρμογή μόνο όταν ανοίγει ή κλείνει κάποια άλλη. Κανένα timer.
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(appLaunched), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(appTerminated), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        activeWatchedIDs = runningWatched()
        apply()
    }

    // MARK: Ενέργειες

    func setManual(_ on: Bool) { manualOn = on; apply() }

    func setAuto(_ on: Bool) {
        autoOn = on
        defaults.set(on, forKey: "autoEnabled")
        apply()
    }

    func setKeepAlive(_ on: Bool) {
        keepAliveOn = on
        defaults.set(on, forKey: "keepAliveEnabled")
        apply()
    }

    /// Αλλάζει (ή επαναφέρει) τις ρυθμίσεις του macOS, με κωδικό διαχειριστή.
    func setUp(_ on: Bool) {
        GameMode.setUp(on, prompt: L(on ? "setup_help" : "setup_remove"))
        isReady = GameMode.isReady
        if !isReady { manualOn = false }
        apply()
    }

    /// Το macOS κρατάει τη ρύθμιση, γι' αυτό διαβάζεται πάντα από εκεί.
    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Login item: %@", error.localizedDescription)
        }
        refreshStatus()
        if on && loginItem != .enabled { SMAppService.openSystemSettingsLoginItems() }
    }

    func add(_ id: String) {
        guard !watchedIDs.contains(id) else { return }
        saveWatched(watchedIDs + [id])
    }

    func remove(_ id: String) { saveWatched(watchedIDs.filter { $0 != id }) }

    func setKeepDevice(_ key: String, name: String, _ on: Bool) {
        keepDevices[key] = on ? name : nil
        defaults.set(keepDevices, forKey: "keepAliveDevices")
        apply()
    }

    func windowShown() {
        guard !visible else { return refreshStatus() }
        visible = true
        outputs = AudioOutput.all()
        bluetooth.start()
        apply()
    }

    func windowClosed() {
        guard visible else { return }
        visible = false
        observeOutputIfNeeded()
        bluetooth.stop()
        if isIdle { onIdle() }
    }

    func shutDown() {
        windowClosed()
        keepAlive.run(on: nil)
        _ = GameMode.set(false)
    }

    func refreshStatus() {
        gameModeOn = GameMode.isOn()
        isReady = GameMode.isReady
        loginItem = SMAppService.mainApp.status
    }

    // MARK: Εσωτερικά

    private func saveWatched(_ ids: [String]) {
        watchedIDs = ids
        defaults.set(ids, forKey: "watchedApps")
        activeWatchedIDs = runningWatched()
        apply()
    }

    private func runningWatched(excluding pid: pid_t? = nil) -> Set<String> {
        Set(NSWorkspace.shared.runningApplications
            .filter { !$0.isTerminated && $0.processIdentifier != pid }
            .compactMap(\.bundleIdentifier)).intersection(watchedIDs)
    }

    @objc private func appLaunched(_ note: Notification) {
        guard let id = app(in: note)?.bundleIdentifier, watchedIDs.contains(id) else { return }
        activeWatchedIDs.insert(id)
        apply()
    }

    @objc private func appTerminated(_ note: Notification) {
        guard let app = app(in: note), let id = app.bundleIdentifier, watchedIDs.contains(id) else { return }
        activeWatchedIDs = runningWatched(excluding: app.processIdentifier)
        apply()
    }

    private func app(in note: Notification) -> NSRunningApplication? {
        note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
    }

    /// Για το αυτόματο χαμηλό latency: ανοιχτή εφαρμογή ΚΑΙ ήχος σε AirPods ή Beats.
    var autoMet: Bool { !activeWatchedIDs.isEmpty && output?.isAirPods == true }
    /// Για το keep alive: ανοιχτή εφαρμογή ΚΑΙ ήχος σε κάποια από τις επιλεγμένες συσκευές.
    var keepMet: Bool { !activeWatchedIDs.isEmpty && output.map { keepDevices[$0.key] != nil } == true }

    private func apply() {
        observeOutputIfNeeded()
        keepAlive.run(on: keepAliveOn && keepMet ? output?.id : nil)
        let wanted = isReady && (manualOn || (autoOn && autoMet))
        if wanted != appliedOn {
            appliedOn = GameMode.set(wanted) ? wanted : nil
            isReady = GameMode.isReady
            if !isReady { manualOn = false }
            if visible { bluetooth.verifySoon() }
        }
        if visible { refreshStatus() }
        if isIdle { onIdle() }
    }

    /// Παρακολουθεί την έξοδο ήχου μόνο όταν τη χρειάζεται το παράθυρο ή τα αυτόματα.
    private func observeOutputIfNeeded() {
        let needed = visible || ((autoOn || keepAliveOn) && !activeWatchedIDs.isEmpty)
        guard needed != observingOutput else { return }
        observingOutput = needed
        if needed {
            AudioOutput.observe(outputListener)
            output = AudioOutput.current()
        } else {
            AudioOutput.stopObserving(outputListener)
        }
    }
}
