import AppKit
import notify

/// Ανάβει το Game Mode με έναν από δύο τρόπους:
/// 1. Αν υπάρχει το Xcode, με το εργαλείο του gamepolicyctl. Δεν χρειάζεται καμία ρύθμιση.
/// 2. Αλλιώς ανοίγει ένα αόρατο βοηθητικό app που δηλώνεται ως παιχνίδι. Χρειάζεται μία φορά
///    ρύθμιση, ώστε το macOS να μη ζητά πλήρη οθόνη και εστίαση.
enum GameMode {
    private static let domain = "com.apple.gamepolicyd"
    private static let keys = ["fullscreenRequirementEnabled", "inputFocusRequirementEnabled"]
    private static let signal = "com.apple.system.console_mode_changed"
    private static let helperURL = Bundle.main.bundleURL.appending(path: "Contents/Helpers/GameModeHelper.app")
    private static var wanted = false
    private static var helper: NSRunningApplication?

    static var isReady: Bool { tool != nil || isSetUp }

    // MARK: Εργαλείο του Xcode

    private static var toolFailed = false

    /// Ψάχνει το ίδιο το Xcode. Το xcrun θα ζητούσε εγκατάσταση εργαλείων σε όσους δεν τα έχουν.
    private static var tool: URL? {
        guard !toolFailed else { return nil }
        return NSWorkspace.shared.urlsForApplications(withBundleIdentifier: "com.apple.dt.Xcode")
            .map { $0.appending(path: "Contents/Developer/usr/bin/gamepolicyctl") }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    private static func runTool(_ policy: String) -> Bool {
        guard let tool else { return false }
        let process = Process()
        process.executableURL = tool
        process.arguments = ["game-mode", "set", policy]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { toolFailed = true; return false }
        process.waitUntilExit()
        toolFailed = process.terminationStatus != 0
        return !toolFailed
    }

    // MARK: Ρύθμιση του macOS

    static var isSetUp: Bool {
        CFPreferencesSynchronize(domain as CFString, kCFPreferencesAnyUser, kCFPreferencesCurrentHost)
        return keys.allSatisfy {
            CFPreferencesCopyValue($0 as CFString, domain as CFString, kCFPreferencesAnyUser, kCFPreferencesCurrentHost) as? Bool == false
        }
    }

    /// Το macOS ζητά το ίδιο τον κωδικό διαχειριστή· η εφαρμογή δεν τον βλέπει.
    static func setUp(_ on: Bool, prompt: String) {
        let file = "/Library/Preferences/\(domain)"
        let command = on
            ? keys.map { "/usr/bin/defaults write \(file) \($0) -bool false" }.joined(separator: " && ") + " && /bin/chmod 644 \(file).plist"
            : keys.map { "/usr/bin/defaults delete \(file) \($0)" }.joined(separator: "; ") + "; true"
        let quoted = prompt.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        var error: NSDictionary?
        NSAppleScript(source: "do shell script \"\(command)\" with prompt \"\(quoted)\" with administrator privileges")?.executeAndReturnError(&error)
        if let error { NSLog("Setup: %@", error) }
    }

    // MARK: Διακόπτης

    /// Επιστρέφει false αν δεν γίνεται με κανέναν τρόπο και χρειάζεται η ρύθμιση.
    static func set(_ on: Bool) -> Bool {
        let done = runTool(on ? "on" : "auto")
        runHelper(on && !done && isSetUp)
        return done || !on || isSetUp
    }

    private static func runHelper(_ on: Bool) {
        wanted = on
        guard on else {
            helper.map { _ = kill($0.processIdentifier, SIGTERM) }
            helper = nil
            return
        }
        guard helper == nil else { return }
        let options = NSWorkspace.OpenConfiguration()
        options.activates = false
        options.addsToRecentItems = false
        options.createsNewApplicationInstance = true
        options.arguments = [String(getpid())]
        NSWorkspace.shared.openApplication(at: helperURL, configuration: options) { app, error in
            DispatchQueue.main.async {
                if let error { NSLog("Helper: %@", error.localizedDescription) }
                guard let app else { return }
                // Μπορεί να έκλεισε ο διακόπτης, ή να άνοιξε δεύτερο, όσο ξεκινούσε.
                if wanted && helper == nil { helper = app } else { _ = kill(app.processIdentifier, SIGTERM) }
            }
        }
    }

    // MARK: Πραγματική κατάσταση του συστήματος

    private static var token: Int32 = NOTIFY_TOKEN_INVALID

    static func observe(_ changed: @escaping () -> Void) {
        notify_register_dispatch(signal, &token, .main) { _ in changed() }
    }

    static func isOn() -> Bool? {
        var state: UInt64 = 0
        guard notify_is_valid_token(token), notify_get_state(token, &state) == NOTIFY_STATUS_OK else { return nil }
        return state != 0
    }
}
