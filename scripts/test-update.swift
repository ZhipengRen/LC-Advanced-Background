// Compile with PluginRelease.swift. All replacements happen inside a test directory.
import Foundation
import CryptoKit

@main
enum UpdateTests {
    static func main() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let folder = root.appendingPathComponent("Tweaks/UIAddOns")
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent(PluginRelease.filename)
        let backup = root.appendingPathComponent("previous.dylib")
        var original = Data(repeating: 0, count: 128)
        original.replaceSubrange(0..<8, with: [207,250,237,254,12,0,0,1])
        original[12] = 6
        original[20] = 32
        try original.write(to: target)
        let release: PluginRelease
        let data: Data
        if CommandLine.arguments.count == 3 {
            let metadata = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
            release = try JSONDecoder().decode(PluginRelease.self, from: metadata)
            data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
        } else {
            data = original + Data([1])
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            let url = URL(string: "https://github.com/ZhipengRen/LC-Advanced-Background/releases/download/v0.9.9/LCAdvancedBackground.dylib")!
            let asset = PluginRelease.Asset(name: PluginRelease.filename, size: data.count, digest: "sha256:" + digest, browser_download_url: url)
            release = PluginRelease(tag_name: "v0.9.9", body: "Notes", draft: false, prerelease: false, assets: [asset])
        }
        try release.validate(data)
        let installer = try PluginInstallation(destination: target, backup: backup)
        var corrupt = data
        corrupt[corrupt.count-1] ^= 1
        do {
            _ = try await installer.install(corrupt, release: release) { _ in fatalError("signed corrupt file") }
            fatalError("accepted corrupt file")
        } catch UpdateFailure.invalid {}
        let unchanged = try Data(contentsOf: target)
        precondition(unchanged == original && !fm.fileExists(atPath: backup.path))
        for scenario in ["unavailable", "partial", "unchanged", "invalid"] {
            let result = try await installer.install(data, release: release) { file in
                if scenario == "partial" || scenario == "invalid" {
                    try! Data([0]).write(to: file)
                }
                return scenario == "unchanged" || scenario == "invalid"
            }
            let installed = try Data(contentsOf: target)
            let previous = try Data(contentsOf: backup)
            precondition(result == .needsManualSigning && installed == data && previous == original)
            try original.write(to: target)
        }
        let signed = data + Data([42])
        let changed = original + Data([9])
        do {
            _ = try await installer.install(data, release: release) { file in
                try! changed.write(to: target)
                return false
            }
            fatalError("overwrote intervening change")
        } catch UpdateFailure.changed {}
        let retained = try Data(contentsOf: target)
        precondition(retained == changed)
        try original.write(to: target)
        let result = try await installer.install(data, release: release) { file in
            try! signed.write(to: file)
            return true
        }
        precondition(result == .signed)
        let current = try Data(contentsOf: target)
        let saved = try Data(contentsOf: backup)
        precondition(current == signed && saved == original)
        print("PASS: \(release.tag_name) asset, digest, automatic and manual signing paths, conflicting change, backup and atomic replace")
    }
}
