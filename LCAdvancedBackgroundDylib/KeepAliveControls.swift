import UIKit

private extension KeepAliveMode {
    var title: String {
        let zh = L10n.isChinese
        switch self {
        case .auto: return zh ? "自动" : "Auto"
        case .appAudio: return zh ? "应用音频" : "App audio"
        case .silentAudio: return zh ? "静音音频" : "Silent audio"
        case .pictureInPicture: return zh ? "画中画" : "Picture in Picture"
        case .location: return zh ? "定位" : "Location"
        case .backgroundTask: return zh ? "限时后台任务" : "Timed task"
        }
    }
}

// Use Immortalizer's typography and the same insets as cardWithContent:.
enum SheetUI {
    static func label(_ text: String, _ font: UIFont, secondary: Bool = false) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = font
        label.textColor = secondary ? IMTheme.secondaryLabel() : .label
        label.numberOfLines = 0
        label.adjustsFontForContentSizeCategory = true
        return label
    }

    static func column(_ views: [UIView], spacing: CGFloat = 3) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .vertical
        stack.spacing = spacing
        return stack
    }

    static func row(_ text: UIView, _ accessory: UIView) -> UIStackView {
        let row = UIStackView(arrangedSubviews: [text, accessory])
        row.spacing = 12
        row.alignment = .center
        accessory.setContentHuggingPriority(.required, for: .horizontal)
        accessory.setContentCompressionResistancePriority(.required, for: .horizontal)
        return row
    }

    static func card(_ content: UIView) -> UIView {
        let card = UIView()
        IMTheme.applyCardStyle(card)
        card.addSubview(content)
        content.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14)
        ])
        return card
    }

    static func button(_ content: UIView, title: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .custom)
        content.isUserInteractionEnabled = false
        content.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: button.trailingAnchor),
            content.topAnchor.constraint(equalTo: button.topAnchor, constant: 6),
            content.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -6),
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
        button.accessibilityLabel = title
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }
}

final class KeepAliveControls: UIStackView {
    private static let changed = "com.john.lcadvancedbackground.keepalive.changed"
    private static var changeToken: Int32 = 0

    static var store: KeepAlivePreference? {
        let base = ThumbnailStore.appGroupPath()?.appendingPathComponent(
            "LiveContainer/LCAdvancedBackground", isDirectory: true)
            ?? ThumbnailStore.directory()?.deletingLastPathComponent()
        return base.map { KeepAlivePreference(directory: $0) }
    }

    static func listenInGuest(home: String) {
        // Register before reading so changes during guest startup cannot be lost.
        func apply() {
            let value = store?.config ?? KeepAliveConfig()
            LCApplyImmortalizerConfig(value.enabled, value.mode.rawValue, value.suppressLifecycle)
        }
        notify_register_dispatch(changed, &changeToken, .main) { _ in apply() }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                               object: nil, queue: .main) { _ in apply() }
        apply()
        guard !home.isEmpty else { return }
        GuestDiagnostics.listen(uuid: URL(fileURLWithPath: home).lastPathComponent)
    }

    private var value = KeepAliveControls.store?.config ?? KeepAliveConfig()
    private weak var guestSettings: InlineDiagnostics?
    private let toggle = UISwitch()
    private let suppression = UISwitch()
    private var options: [(KeepAliveMode, UIButton, UIImageView)] = []
    private let scope = UILabel()
    private let caption = L10n.isChinese ? "适用于所有多任务应用" : "All multitask apps"

    private func update(_ change: (inout KeepAliveConfig) -> Void) {
        var next = value
        change(&next)
        do {
            guard let store = Self.store else { throw CocoaError(.fileNoSuchFile) }
            try store.write(next)
            value = next
            notify_post(Self.changed)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                self?.guestSettings?.refresh()
            }
            scope.text = caption
            scope.textColor = .secondaryLabel
        } catch {
            scope.text = L10n.isChinese ? "无法保存，请重试" : "Save failed. Try again."
            scope.textColor = .systemRed
        }
        render()
    }

    private func render() {
        toggle.isOn = value.enabled
        suppression.isOn = value.suppressLifecycle
        for (option, button, icon) in options {
            let selected = value.mode == option
            icon.image = UIImage(systemName: selected ? "checkmark.circle.fill" : "circle")
            icon.tintColor = selected ? IMTheme.accent() : .tertiaryLabel
            button.accessibilityTraits = selected ? [.button, .selected] : .button
        }
    }

    init(front: RunningAppEntry?, multitask: UIView) {
        super.init(frame: .zero)
        axis = .vertical
        spacing = 12
        let zh = L10n.isChinese
        scope.text = caption
        scope.numberOfLines = 0
        scope.font = IMTheme.captionFont()
        scope.adjustsFontForContentSizeCategory = true
        scope.textColor = .secondaryLabel
        let title = zh ? "全局后台保活" : "Global keep-alive"
        toggle.onTintColor = IMTheme.accent()
        toggle.accessibilityLabel = title
        toggle.accessibilityHint = caption
        toggle.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.update { $0.enabled = self.toggle.isOn }
        }, for: .valueChanged)
        let heading = SheetUI.column([SheetUI.label(title, IMTheme.titleFont()), scope])
        addArrangedSubview(SheetUI.card(SheetUI.row(heading, toggle)))

        let modes = SheetUI.column([SheetUI.label(zh ? "模式" : "Mode", IMTheme.headlineFont())], spacing: 4)
        for option in KeepAliveMode.allCases {
            let hint: String
            switch option {
            case .auto: hint = zh ? "根据各应用的后台能力自动选择" : "Choose automatically for each app"
            case .appAudio: hint = zh ? "使用应用正在播放的音频" : "Use existing audio playback"
            case .silentAudio: hint = zh ? "使用静音音频引擎" : "Use a silent audio engine"
            case .pictureInPicture: hint = zh ? "离开应用时显示画中画窗口" : "Show a PiP window when leaving the app"
            case .location: hint = zh ? "低功耗定位，需在各应用中授权" : "Low-power updates require per-app permission"
            case .backgroundTask: hint = zh ? "仅在系统允许的时间内运行" : "Limited by the system time allowance"
            }
            let text = SheetUI.column([SheetUI.label(option.title, IMTheme.bodyFont()),
                                       SheetUI.label(hint, IMTheme.captionFont(), secondary: true)])
            let icon = UIImageView()
            icon.contentMode = .scaleAspectFit
            let button = SheetUI.button(SheetUI.row(text, icon), title: option.title) { [weak self] in
                self?.update { $0.mode = option }
            }
            button.accessibilityHint = hint
            options.append((option, button, icon))
            modes.addArrangedSubview(button)
        }
        addArrangedSubview(SheetUI.card(modes))
        let lifecycle = zh ? "强力抑制生命周期事件" : "Aggressive lifecycle suppression"
        let note = zh ? "阻止应用接收失去活跃和进入后台的通知。若应用无法保存状态，请关闭此项。" :
            "Suppress inactive and background notifications. Turn this off if apps lose state."
        suppression.onTintColor = IMTheme.accent()
        suppression.accessibilityLabel = lifecycle
        suppression.accessibilityHint = note
        suppression.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.update { $0.suppressLifecycle = self.suppression.isOn }
        }, for: .valueChanged)
        let labels = SheetUI.column([SheetUI.label(lifecycle, IMTheme.headlineFont()),
                                     SheetUI.label(note, IMTheme.captionFont(), secondary: true)])
        addArrangedSubview(SheetUI.card(SheetUI.row(labels, suppression)))
        addArrangedSubview(SheetUI.card(multitask))
        render()

        if let front {
            let settings = InlineDiagnostics(entry: front)
            guestSettings = settings
            addArrangedSubview(settings)
        }
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
}
