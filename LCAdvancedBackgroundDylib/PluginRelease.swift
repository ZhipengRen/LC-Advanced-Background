import Foundation
import CryptoKit

struct PluginRelease: Decodable {
    static let filename = "LCAdvancedBackground.dylib"
    struct Asset: Decodable {
        let name: String
        let size: Int
        let digest: String?
        let browser_download_url: URL
    }
    let tag_name: String
    let body: String?
    let draft: Bool
    let prerelease: Bool
    let assets: [Asset]?

    var asset: Asset? {
        guard !draft, !prerelease,
              tag_name.range(of: #"^v?[0-9]+\.[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil
        else { return nil }
        let expected = "https://github.com/ZhipengRen/LC-Advanced-Background/releases/download/\(tag_name)/\(Self.filename)"
        return assets?.first {
            $0.name == Self.filename && $0.browser_download_url.absoluteString == expected &&
            (32...32_000_000).contains($0.size) && $0.digest?.hasPrefix("sha256:") == true
        }
    }

    func validate(_ data: Data) throws {
        guard let asset, data.count == asset.size, Self.isDylib(data),
              asset.digest == "sha256:" + SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined()
        else { throw UpdateFailure.invalid }
    }

    static func isDylib(_ data: Data) -> Bool {
        // 64-bit little-endian ARM64, MH_DYLIB, complete load-command region.
        guard data.count >= 32, data.prefix(8).elementsEqual([0xcf,0xfa,0xed,0xfe,12,0,0,1]),
              data[12..<16].elementsEqual([6,0,0,0]) else { return false }
        let size = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 20, as: UInt32.self) }
        return size > 0 && Int(size) <= data.count - 32
    }
}

enum UpdateFailure: Error {
    case invalid, unsupported, changed
}

struct PluginInstallation {
    let destination: URL
    let backup: URL
    private let original: Data

    init(destination: URL, backup: URL) throws {
        let folder = destination.deletingLastPathComponent()
        guard destination.pathExtension == "dylib",
              folder.lastPathComponent == "Tweaks" ||
                (folder.lastPathComponent == "UIAddOns" && folder.deletingLastPathComponent().lastPathComponent == "Tweaks"),
              try destination.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]).isRegularFile == true,
              destination.resolvingSymlinksInPath() == folder.resolvingSymlinksInPath().appendingPathComponent(destination.lastPathComponent)
        else { throw UpdateFailure.unsupported }
        self.destination = destination
        self.backup = backup
        original = try Data(contentsOf: destination)
        guard PluginRelease.isDylib(original) else { throw UpdateFailure.unsupported }
    }

    enum Outcome { case signed, needsManualSigning }

    func install(_ data: Data, release: PluginRelease,
                 sign: (URL) async -> Bool) async throws -> Outcome {
        try release.validate(data)
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: staging) }
        let file = staging.appendingPathComponent(PluginRelease.filename)
        try data.write(to: file)
        let outcome: Outcome
        if await sign(file), let signed = try? Data(contentsOf: file),
           PluginRelease.isDylib(signed), signed != data {
            outcome = .signed
        } else {
            // The signer can fail after modifying the staged file. Install the
            // verified release bytes so the user can sign a clean copy in LC.
            try data.write(to: file, options: .atomic)
            outcome = .needsManualSigning
        }
        guard try Data(contentsOf: destination) == original else { throw UpdateFailure.changed }
        try fm.createDirectory(at: backup.deletingLastPathComponent(), withIntermediateDirectories: true)
        try original.write(to: backup, options: .atomic)
        // Never truncate an image mapped in a running process. Only the final
        // rename changes the live path; mirrors refresh on the next host launch.
        guard rename(file.path, destination.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        return outcome
    }
}
