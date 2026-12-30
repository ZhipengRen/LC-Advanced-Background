// Compile with KeepAlivePreference.swift on macOS. Each child simulates a fresh reader.
import Foundation

@main
enum KeepAliveTests {
    static func main() throws {
        if CommandLine.arguments.count == 5 {
            let args = CommandLine.arguments
            let store = KeepAlivePreference(directory: URL(fileURLWithPath: args[1]))
            let expected = KeepAliveConfig(enabled: args[2] == "true",
                mode: KeepAliveMode(rawValue: Int32(args[3])!)!, suppressLifecycle: args[4] == "true")
            precondition(store.config == expected)
            return
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let host = KeepAlivePreference(directory: dir)
        let reader = KeepAlivePreference(directory: dir)
        precondition(host.config == KeepAliveConfig(enabled: false, mode: .auto, suppressLifecycle: true))
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data([1]).write(to: dir.appendingPathComponent("keep-alive.enabled"))
        precondition(reader.config == KeepAliveConfig(enabled: true))
        for mode in KeepAliveMode.allCases {
            for suppress in [false, true] {
                for enabled in [true, false] {
                    let next = KeepAliveConfig(enabled: enabled, mode: mode, suppressLifecycle: suppress)
                    try host.write(next)
                    precondition(reader.config == next)
                    let child = Process()
                    child.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
                    child.arguments = [dir.path, String(enabled), String(mode.rawValue), String(suppress)]
                    try child.run()
                    child.waitUntilExit()
                    precondition(child.terminationStatus == 0)
                }
            }
        }
        try Data("invalid".utf8).write(to: dir.appendingPathComponent("keep-alive.json"))
        precondition(reader.config == KeepAliveConfig())
        print("PASS: legacy switch, 24 cross-process configuration combinations and invalid data")
    }
}
