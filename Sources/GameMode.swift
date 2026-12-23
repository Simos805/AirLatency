import Foundation

/// Ελέγχει το Game Mode μέσω του gamepolicyctl του Xcode.
enum GameMode {
    static let tool: String? = {
        let standard = "/Applications/Xcode.app/Contents/Developer/usr/bin/gamepolicyctl"
        if FileManager.default.isExecutableFile(atPath: standard) { return standard }
        let found = run("/usr/bin/xcrun", ["--find", "gamepolicyctl"])
        return found.ok ? found.output.trimmingCharacters(in: .whitespacesAndNewlines) : nil
    }()

    static func set(_ policy: String) -> Bool {
        guard let tool else { return false }
        return run(tool, ["game-mode", "set", policy]).ok
    }

    /// Η πραγματική κατάσταση του συστήματος, nil αν δεν διαβάζεται.
    static func isOn() -> Bool? {
        guard let tool else { return nil }
        let result = run(tool, ["game-mode", "status"])
        guard result.ok else { return nil }
        let text = result.output.replacingOccurrences(
            of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
        if text.contains("Game mode is on") { return true }
        if text.contains("Game mode is off") { return false }
        return nil
    }

    private static func run(_ path: String, _ args: [String]) -> (ok: Bool, output: String) {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return (false, "") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus == 0, String(decoding: data, as: UTF8.self))
    }
}
