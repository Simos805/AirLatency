import AppKit

// Όσο τρέχει, το macOS βλέπει ένα ανοιχτό «παιχνίδι» και κρατά ενεργό το Game Mode.
// Δεν έχει παράθυρο ούτε εικονίδιο και κλείνει μόνο του αν κλείσει το AirLatency.
guard let parent = CommandLine.arguments.dropFirst().first.flatMap({ pid_t($0) }), kill(parent, 0) == 0 else { exit(1) }
let watcher = DispatchSource.makeProcessSource(identifier: parent, eventMask: .exit, queue: .main)
watcher.setEventHandler { exit(0) }
watcher.resume()
NSApplication.shared.run()
