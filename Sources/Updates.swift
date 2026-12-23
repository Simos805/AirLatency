import Sparkle

/// Ενημερώσεις μέσω Sparkle. Ψάχνει κάθε μέρα ή εβδομάδα και δεν πετάει ποτέ παράθυρο από το παρασκήνιο:
/// αν βρει νέα έκδοση, εμφανίζεται ένα κουμπί στο παράθυρο της εφαρμογής.
final class Updates: NSObject, ObservableObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    @Published private(set) var isWaiting = false
    private let willRelaunch: () -> Void
    private var controller: SPUStandardUpdaterController!

    init(willRelaunch: @escaping () -> Void) {
        self.willRelaunch = willRelaunch
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)
    }

    var canCheck: Bool { controller.updater.canCheckForUpdates }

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

    func check() { controller.checkForUpdates(nil) }

    /// Το συνηθισμένο κλείσιμο στέλνει την εφαρμογή στο παρασκήνιο, άρα η εγκατάσταση θα περίμενε για πάντα.
    func updaterWillRelaunchApplication(_ updater: SPUUpdater) { willRelaunch() }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool { false }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        isWaiting = !handleShowingUpdate
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { isWaiting = false }

    func standardUserDriverWillFinishUpdateSession() { isWaiting = false }
}
