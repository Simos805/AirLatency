import Sparkle

/// Ενημερώσεις μέσω Sparkle. Ψάχνει μία φορά τη μέρα και δεν πετάει ποτέ παράθυρο από το παρασκήνιο:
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

    var isAutomatic: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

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
