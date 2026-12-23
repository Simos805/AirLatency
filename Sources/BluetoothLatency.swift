import Foundation

/// Διαβάζει από το log του macOS το latency που ορίζει το Bluetooth στα ακουστικά.
/// (Το kAudioDevicePropertyLatency δηλώνει πάντα 160 ms στα AirPods.)
///
/// Τρέχει μόνο όσο είναι ανοιχτό το παράθυρο: ένα μόνιμο `log stream` θα κρατούσε
/// ξύπνιο το diagnosticd και θα έκαιγε μπαταρία χωρίς λόγο.
final class BluetoothLatency {
    var onChange: ((Int) -> Void)?
    private var stream: Process?
    private var history: Process?
    private var pending = Data()
    private var liveCount = 0
    /// Αλλάζει σε κάθε start/stop, ώστε να αγνοούνται καθυστερημένα αποτελέσματα.
    private var session = 0

    private static let predicate = """
        process == "coreaudiod" AND subsystem == "com.apple.bluetooth" AND \
        (eventMessage CONTAINS "In ear-Latency change" OR eventMessage CONTAINS "Device In ear delay")
        """

    func start() {
        guard stream == nil else { return }
        session += 1
        let current = session
        openStream(session: current)
        load(["1h", "6h"], session: current)
    }

    private func openStream(session current: Int) {
        guard current == session else { return }
        pending = Data()
        let (process, pipe) = Self.log(["stream"])
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                // Η ροή έπεσε: ξαναξεκινά, αν το παράθυρο είναι ακόμα ανοιχτό.
                handle.readabilityHandler = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self?.openStream(session: current) }
                return
            }
            DispatchQueue.main.async { self?.receive(data, session: current) }
        }
        try? process.run()
        stream = process
    }

    /// Διασταυρώνει την τιμή με το αποθηκευμένο log, μήπως η ζωντανή ροή έχασε κάτι.
    /// Η αλλαγή latency ολοκληρώνεται σε περίπου ένα δευτερόλεπτο.
    func verifySoon() {
        let current = session
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, self.stream != nil else { return }
            self.load(["15s"], session: current)
        }
    }

    func stop() {
        session += 1
        for process in [stream, history] where process?.isRunning == true { process?.terminate() }
        stream = nil
        history = nil
    }

    /// Η τελευταία γνωστή τιμή. Ψάχνει πρώτα το πρόσφατο log, που είναι γρήγορο.
    /// Αν στο μεταξύ έρθει ζωντανή τιμή, υπερισχύει εκείνη.
    private func load(_ windows: [String], session current: Int) {
        guard let window = windows.first, current == session else { return }
        let seen = liveCount
        let (process, pipe) = Self.log(["show", "--last", window])
        guard (try? process.run()) != nil else { return }
        history = process
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let latest = String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap(Self.parse).last
            DispatchQueue.main.async {
                guard let self, current == self.session, self.liveCount == seen else { return }
                self.history = nil
                if let latest { self.onChange?(latest) } else { self.load(Array(windows.dropFirst()), session: current) }
            }
        }
    }

    private func receive(_ data: Data, session current: Int) {
        guard current == session else { return }
        pending.append(data)
        while let end = pending.firstIndex(of: 0x0A) {
            let line = String(decoding: pending[pending.startIndex..<end], as: UTF8.self)
            pending = Data(pending[pending.index(after: end)...])
            if let value = Self.parse(line[...]) { liveCount += 1; onChange?(value) }
        }
    }

    private static func parse(_ line: Substring) -> Int? {
        guard let match = line.firstMatch(
            of: /(?:In ear-Latency change.*latency|Device In ear delay) (\d+) ?[Mm][Ss]ec/) else { return nil }
        return Int(match.1)
    }

    private static func log(_ command: [String]) -> (Process, Pipe) {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        process.arguments = command + ["--style", "compact", "--predicate", predicate]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        return (process, pipe)
    }
}
