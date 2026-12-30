import UIKit

@MainActor
final class PluginUpdater {
    static let shared = PluginUpdater()
    static let stateChanged = Notification.Name("LCABInstallationStateChanged")
    private let zh = L10n.isChinese
    private var destination: URL?
    private var pending: PluginRelease?
    private var overlay: UIWindow?
    private(set) var status: String? {
        didSet { NotificationCenter.default.post(name: Self.stateChanged, object: nil) }
    }

    func start(path: String) {
        if !path.isEmpty { destination = URL(fileURLWithPath: path) }
        NotificationCenter.default.addObserver(self, selector: #selector(updateFound(_:)),
            name: .LCABUpdateAvailable, object: IMUpdateChecker.shared)
        NotificationCenter.default.addObserver(self, selector: #selector(activated(_:)),
            name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    @objc private func activated(_ note: Notification) { presentPending() }
    @objc private func updateFound(_ note: Notification) { showAvailable() }

    func showAvailable() {
        let checker = IMUpdateChecker.shared
        guard status == nil, overlay == nil, checker.updateAvailable else { return }
        guard let data = checker.releaseData else {
            checker.checkManually()
            return
        }
        guard let release = try? JSONDecoder().decode(PluginRelease.self, from: data),
              !release.draft, !release.prerelease else { return }
        var comparison = ComparisonResult.orderedSame
        guard IMCompareVersions(release.tag_name, LCABVersionString, &comparison),
              comparison == .orderedDescending else { return }
        pending = release
        presentPending()
    }

    @objc private func presentPending() {
        guard let release = pending, overlay == nil, status == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }) else { return }
        pending = nil
        let tag = release.tag_name
        let title = zh ? "LC高级后台有新版本 \(tag)" : "LCAdvancedBackground \(tag)"
        let notes = release.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let message = notes.isEmpty ? (zh ? "此版本未提供更新说明。" : "No release notes provided.") : notes
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L10n.cancel, style: .cancel) { [weak self] _ in self?.dismiss() })
        alert.addAction(UIAlertAction(title: zh ? "下载并替换" : "Download and replace", style: .default) { [weak self] _ in
            guard let self else { return }
            self.dismiss()
            self.status = self.zh ? "正在下载并验证…" : "Downloading and verifying…"
            Task { await self.install(release, scene: scene) }
        })
        present(alert, scene: scene)
    }

    private func present(_ alert: UIAlertController, scene: UIWindowScene) {
        let window = UIWindow(windowScene: scene)
        let presenter = UIViewController()
        presenter.view.backgroundColor = .clear
        window.rootViewController = presenter
        window.windowLevel = .alert + 1
        overlay = window
        window.isHidden = false
        DispatchQueue.main.async { [weak presenter] in
            presenter?.present(alert, animated: true)
        }
    }

    private func dismiss() {
        overlay?.isHidden = true
        overlay = nil
    }

    private func install(_ release: PluginRelease, scene: UIWindowScene) async {
        let title: String
        let message: String
        var failed = false
        do {
            guard let asset = release.asset else { throw UpdateFailure.invalid }
            guard let destination else { throw UpdateFailure.unsupported }
            let support = try FileManager.default.url(for: .applicationSupportDirectory,
                                                     in: .userDomainMask, appropriateFor: nil, create: true)
            let installation = try PluginInstallation(destination: destination,
                backup: support.appendingPathComponent("LCAdvancedBackground/previous.dylib"))
            let session = URLSession(configuration: .ephemeral)
            defer { session.finishTasksAndInvalidate() }
            let (file, response) = try await session.download(from: asset.browser_download_url)
            defer { try? FileManager.default.removeItem(at: file) }
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  response.url?.scheme == "https",
                  try file.resourceValues(forKeys: [.fileSizeKey]).fileSize == asset.size
            else { throw UpdateFailure.invalid }
            let data = try Data(contentsOf: file)
            status = zh ? "正在签名并替换…" : "Signing and replacing…"
            let result = try await installation.install(data, release: release) { url in
                await withCheckedContinuation { continuation in
                    LCABSignUpdate(url) { continuation.resume(returning: $0) }
                }
            }
            switch result {
            case .signed:
                title = zh ? "已安装 \(release.tag_name)" : "Installed \(release.tag_name)"
                message = zh ? "请彻底退出并重启 LiveContainer 和多任务应用，使更新生效。" :
                    "Fully restart LiveContainer and multitask apps to load the update."
                status = title + (zh ? "，请重启" : ". Restart required.")
            case .needsManualSigning:
                let manager = destination.deletingLastPathComponent().lastPathComponent == "UIAddOns"
                    ? "Add-ons" : (zh ? "模块" : "Modules")
                title = zh ? "已替换为 \(release.tag_name)，请手动签名" :
                    "Updated to \(release.tag_name). Manual signing required"
                message = zh ? "自动签名未成功，新版文件已保留。请先在 LiveContainer 的「\(manager)」中为 \(destination.lastPathComponent) 点「Sign」，签名成功后再重启。" :
                    "Automatic signing failed. The new file is in place. In LiveContainer → \(manager), tap Sign for \(destination.lastPathComponent) before restarting."
                status = title
            }
        } catch {
            failed = true
            status = nil
            title = zh ? "更新失败，未替换插件" : "Update failed. Plugin unchanged."
            switch error {
            case UpdateFailure.invalid:
                message = zh ? "发布包缺失或校验失败。" : "Missing or invalid release asset."
            case UpdateFailure.unsupported:
                message = zh ? "当前安装位置不支持自动替换，请通过 Add-ons 手动导入并签名。" :
                    "This installation path does not support replacement. Import and sign manually in Add-ons."
            case UpdateFailure.changed:
                message = zh ? "插件已被其他操作修改，请重启后重试。" : "The plugin changed. Restart and retry."
            default: message = error.localizedDescription
            }
        }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        if failed {
            alert.addAction(UIAlertAction(title: zh ? "打开发布页" : "Open release page", style: .default) { [weak self] _ in
                self?.dismiss()
                UIApplication.shared.open(IMUpdateChecker.shared.releaseURL)
            })
        }
        alert.addAction(UIAlertAction(title: zh ? "好" : "OK", style: .cancel) { [weak self] _ in self?.dismiss() })
        present(alert, scene: scene)
    }
}
