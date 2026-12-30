import Foundation

// Raw values follow IMStrategy.h. Upstream retired value 5.
enum KeepAliveMode: Int32, Codable, CaseIterable {
    case auto = 0, appAudio, silentAudio, pictureInPicture, location, backgroundTask = 6
}

struct KeepAliveConfig: Codable, Equatable {
    var enabled = false
    var mode: KeepAliveMode = .auto
    var suppressLifecycle = true
}

// One atomic snapshot, written only by the host and read by every LiveProcess.
struct KeepAlivePreference {
    let directory: URL
    private var file: URL { directory.appendingPathComponent("keep-alive.json") }

    var config: KeepAliveConfig {
        if let data = try? Data(contentsOf: file) {
            return (try? JSONDecoder().decode(KeepAliveConfig.self, from: data)) ?? KeepAliveConfig()
        }
        let legacy = directory.appendingPathComponent("keep-alive.enabled")
        return KeepAliveConfig(enabled: (try? Data(contentsOf: legacy)) == Data([1]))
    }

    func write(_ config: KeepAliveConfig) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(config).write(to: file, options: .atomic)
    }
}
