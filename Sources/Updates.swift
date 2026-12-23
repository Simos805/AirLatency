import Sparkle

/// Ενημερώσεις μέσω Sparkle. Ψάχνει κάθε μέρα ή εβδομάδα και δεν πετάει ποτέ παράθυρο από το παρασκήνιο:
/// αν βρει νέα έκδοση, εμφανίζεται ένα κουμπί στο παράθυρο της εφαρμογής. Με την αυτόματη εγκατάσταση
/// την κατεβάζει και την εγκαθιστά μόνο του, όταν η εφαρμογή δεν χρησιμοποιείται.
final class Updates: NSObject, ObservableObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    @Published private(set) var isWaiting = false
    private let willRelaunch: () -> Void
    private let isIdle: () -> Bool
    private var install: (() -> Void)?
    private var waiting: DispatchWorkItem?
    private var controller: SPUStandardUpdaterController!

    init(isIdle: @escaping () -> Bool, willRelaunch: @escaping () -> Void) {
        self.isIdle = isIdle
        self.willRelaunch = willRelaunch
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)
    }

    var canCheck: Bool { install != nil || controller.updater.canCheckForUpdates }

    enum Schedule: String, CaseIterable { case daily, weekly, never }

    /// Αποθηκεύεται από το ίδιο το Sparkle.
    var schedule: Schedule {
        get {
            guard controller.updater.automaticallyChecksForUpdates else { return .never }
            return controller.updater.updateCheckInterval > Self.day ? .weekly : .daily
        }
        set {
            objectWillChange.send()
            controller.updater.automaticallyChecksForUpdates = newValue != .never
            if newValue != .never { controller.updater.updateCheckInterval = newValue == .weekly ? 7 * Self.day : Self.day }
        }
    }

    private static let day: TimeInterval = 86_400

    var installsAutomatically: Bool {
        get { controller.updater.automaticallyDownloadsUpdates }
        set {
            objectWillChange.send()
            controller.updater.automaticallyDownloadsUpdates = newValue
            installWhenIdle()
        }
    }

    /// Αν μια ενημέρωση έχει ήδη κατέβει, την εγκαθιστά αμέσως.
    func check() {
        if let install { install() } else { controller.checkForUpdates(nil) }
    }

    // MARK: Αυτόματη εγκατάσταση

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem, immediateInstallationBlock: @escaping () -> Void) -> Bool {
        install = immediateInstallationBlock
        isWaiting = true
        installWhenIdle()
        return true
    }

    /// Περιμένει μισό λεπτό, μήπως η παύση είναι στιγμιαία, π.χ. όταν τα AirPods αλλάζουν συσκευή.
    func installWhenIdle() {
        waiting?.cancel()
        guard install != nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, let install = self.install, self.installsAutomatically, self.isIdle() else { return }
            UserDefaults.standard.set(Self.build, forKey: Self.quietKey)
            install()
        }
        waiting = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 30, execute: work)
    }

    private static let quietKey = "updatedQuietlyFrom"
    private static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "" }

    /// Μετά από αυτόματη ενημέρωση η εφαρμογή ξανανοίγει χωρίς παράθυρο. Αν η εγκατάσταση απέτυχε, το build είναι ίδιο.
    static func consumeQuietRelaunch() -> Bool {
        defer { UserDefaults.standard.removeObject(forKey: quietKey) }
        return UserDefaults.standard.string(forKey: quietKey).map { $0 != build } ?? false
    }

    /// Το συνηθισμένο κλείσιμο στέλνει την εφαρμογή στο παρασκήνιο, άρα η εγκατάσταση θα περίμενε για πάντα.
    func updaterWillRelaunchApplication(_ updater: SPUUpdater) { willRelaunch() }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool { false }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        isWaiting = !handleShowingUpdate
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { isWaiting = false }

    func standardUserDriverWillFinishUpdateSession() { isWaiting = install != nil }
}
