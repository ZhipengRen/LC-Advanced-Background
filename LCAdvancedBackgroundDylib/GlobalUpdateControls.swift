import UIKit

// Owned by the LiveContainer host, independent of the selected guest and its IPC.
final class GlobalUpdateControls: UIStackView {
    private let automatic = UISwitch()
    private let check = UIButton(type: .system)
    private let release = UIButton(type: .system)
    private let status = SheetUI.label("", IMTheme.captionFont(), secondary: true)

    static func startChecks() {
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                               object: nil, queue: .main) { _ in
            IMUpdateChecker.shared.checkIfNeeded()
        }
        if UIApplication.shared.applicationState == .active {
            IMUpdateChecker.shared.checkIfNeeded()
        }
    }

    init() {
        super.init(frame: .zero)
        axis = .vertical
        spacing = 12
        let zh = L10n.isChinese
        let title = zh ? "自动检查更新" : "Automatic update checks"
        automatic.accessibilityLabel = title
        automatic.onTintColor = IMTheme.accent()
        automatic.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            IMUpdateChecker.shared.automaticChecks = self.automatic.isOn
        }, for: .valueChanged)
        let row = SheetUI.row(SheetUI.label(title, IMTheme.bodyFont()), automatic)
        check.setTitle(zh ? "检查更新" : "Check for updates", for: .normal)
        check.contentHorizontalAlignment = .leading
        check.addAction(UIAction { _ in IMUpdateChecker.shared.checkManually() }, for: .touchUpInside)
        release.setTitle(zh ? "查看更新" : "View update", for: .normal)
        release.contentHorizontalAlignment = .leading
        release.addAction(UIAction { _ in
            PluginUpdater.shared.showAvailable()
        }, for: .touchUpInside)
        let note = SheetUI.label(zh ? "自动签名失败仍会替换为新版，请手动签名后再重启。" :
            "If automatic signing fails, the new file stays installed. Sign it manually before restarting.",
            IMTheme.captionFont(), secondary: true)
        addArrangedSubview(SheetUI.card(SheetUI.column([row, check, status, note, release], spacing: 10)))

        let github = UIButton(type: .system)
        github.setTitle("GitHub", for: .normal)
        github.titleLabel?.font = IMTheme.headlineFont()
        github.setTitleColor(.label, for: .normal)
        github.contentHorizontalAlignment = .leading
        github.addAction(UIAction { _ in
            if let url = URL(string: "https://github.com/ZhipengRen/LC-Advanced-Background") {
                UIApplication.shared.open(url)
            }
        }, for: .touchUpInside)
        addArrangedSubview(SheetUI.card(github))
        NotificationCenter.default.addObserver(self, selector: #selector(render(_:)),
            name: .IMUpdateDidChange, object: IMUpdateChecker.shared)
        NotificationCenter.default.addObserver(self, selector: #selector(render(_:)),
            name: PluginUpdater.stateChanged, object: nil)
        render()
        IMUpdateChecker.shared.checkIfNeeded()
    }

    @objc private func render(_ notification: Notification? = nil) {
        let checker = IMUpdateChecker.shared
        automatic.isOn = checker.automaticChecks
        let progress = PluginUpdater.shared.status
        check.isEnabled = !checker.checking && progress == nil
        status.text = progress ?? checker.statusText
        release.isHidden = !checker.updateAvailable || progress != nil || checker.checking
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
}
