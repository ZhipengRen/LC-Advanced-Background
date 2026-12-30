import UIKit

/// UserDefaults keys for the strip appearance settings.
enum StripKey {
    static let width = "LCAB.stripW"
    static let height = "LCAB.stripH"
    static let alpha = "LCAB.stripAlpha"
    static let radius = "LCAB.stripRadius"
    static let tintButtons = "LCAB.tintButtons"
}

// MARK: - Edge strip entry (our own control, not the dock's)

/// Transparent liquid-glass rounded strip docked to a screen
/// edge; tap opens the card switcher, drag moves it between
/// edges. The official dock is kept collapsed and hidden so only
/// this entry shows.
final class FloatingOrb: NSObject {
    static let shared = FloatingOrb()

    private var window: UIWindow?
    private var timer: Timer?
    private var isDragging = false
    private weak var manager: NSObject?
    private let defaults = UserDefaults.standard
    private var lastFrame = CGRect.null
    private var glass: UIVisualEffectView?
    private var button: UIButton?
    private var panel: UIWindow?
    private var windowedUUIDs = Set<String>()
    private let sideKey = "LCAdvancedBackground.stripOnRight"
    private let yKey = "LCAdvancedBackground.stripYRatio"

    private override init() { super.init() }
    private func pref(_ key: String, _ def: Double) -> CGFloat {
        CGFloat(defaults.object(forKey: key) as? Double ?? def)
    }
    private var stripW: CGFloat { pref(StripKey.width, 20) }
    private var stripH: CGFloat { pref(StripKey.height, 96) }
    private var hitW: CGFloat { max(34, stripW + 14) }

    func start(manager: NSObject) {
        self.manager = manager
        timer?.invalidate()
        let timer = Timer(timeInterval: 0.3, repeats: true) {
            [weak self] _ in self?.refresh()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        refresh()
    }

    private weak var cachedDock: UIView?

    private func refresh() {
        guard let manager else { return }
        // Keep the official dock collapsed and out of sight; the
        // strip replaces it as the entry point.
        if (manager.value(forKey: "isCollapsed") as? Bool) == false {
            manager.setValue(true, forKey: "isCollapsed")
            EdgeDockAutoCollapse.notify(manager)
        }
        if cachedDock == nil {
            cachedDock = Self.dockView(of: manager)
        }
        cachedDock?.isHidden = true
        let live = RunningApps.shared.liveEntries()
        // A window maximized from its own bar button goes to
        // the very front (unlike card switching, which keeps
        // floating windows above the full-screen app).
        for entry in live {
            guard let view = entry.view, !view.isHidden
            else { continue }
            let maximized = CardSwitcher.isMaximized(view)
            // A card switch to a full-screen app is not a
            // maximize from its own window bar; pinning it
            // here would cover floating windows and force a
            // re-raise (visible guest redraw) right after.
            let justCardSwitched =
                CardSwitcher.lastCardSwitchUUID == entry.uuid
                && (CardSwitcher.lastCardSwitchAt.map {
                    Date().timeIntervalSince($0) < 3
                } ?? false)
            // Only a window that was visibly floating on a
            // previous tick, maximized while the switcher is
            // closed, counts as a bar maximize worth pinning.
            if maximized, windowedUUIDs.contains(entry.uuid),
               !justCardSwitched, !CardSwitcher.shared.isOpen {
                view.superview?.bringSubviewToFront(view)
                CardSwitcher.pinnedFrontUUID = entry.uuid
                // CardSwitcher.lastZAction =
                //     "tickpin " + entry.name + " "
                //     + CardSwitcher.timeStamp()
            }
            if maximized {
                windowedUUIDs.remove(entry.uuid)
                CardSwitcher.clearBarVerified(entry.uuid)
            } else if !CardSwitcher.shared.isOpen,
                      view.alpha > 0.1 {
                windowedUUIDs.insert(entry.uuid)
            }
        }
        live.forEach(CardSwitcher.syncWindowBar)
        live.forEach(CardSwitcher.syncForeground)
        CardSwitcher.prunePaused(
            liveUUIDs: Set(live.map(\.uuid)))

        let entries = RunningApps.shared.liveEntries()
        guard !entries.isEmpty, !CardSwitcher.shared.isOpen,
              let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene }).first
        else {
            window?.isHidden = true
            return
        }
        if window == nil {
            buildWindow(scene: scene)
        }
        // The 0.3s refresh must not fight an in-progress drag:
        // repositioning here would snap the strip back to its
        // saved edge mid-gesture.
        if !isDragging {
            positionWindow(in: scene)
        }
        window?.isHidden = false
        // Covers opening a full-screen app from the LC home
        // page, links, etc. (at most ~0.3s covered).
        CardSwitcher.raiseFloatingWindows()
    }

    private func buildWindow(scene: UIWindowScene) {
        let strip = UIWindow(windowScene: scene)
        strip.windowLevel = .alert
        strip.backgroundColor = .clear
        let viewController = UIViewController()
        viewController.view.backgroundColor = .clear

        // Transparent liquid-glass strip; the window is wider
        // than the strip so the tap target stays comfortable.
        let glass = Self.makeGlass(radius: 10)
        glass.frame = CGRect(x: 7, y: 0, width: 20, height: 96)
        viewController.view.addSubview(glass)

        let button = UIButton(type: .custom)
        button.frame = CGRect(x: 0, y: 0, width: 34, height: 96)
        button.addTarget(self, action: #selector(tapped),
                         for: .touchUpInside)
        button.addGestureRecognizer(UIPanGestureRecognizer(
            target: self, action: #selector(panned(_:))))
        button.addGestureRecognizer(UILongPressGestureRecognizer(
            target: self, action: #selector(longPressed(_:))))
        viewController.view.addSubview(button)
        self.glass = glass
        self.button = button

        strip.rootViewController = viewController
        window = strip
    }

    private func positionWindow(in scene: UIWindowScene) {
        guard let window else { return }
        let screen = scene.coordinateSpace.bounds
        let onRight = defaults.object(forKey: sideKey) as? Bool ?? true
        let yRatio = defaults.object(forKey: yKey) as? Double ?? 0.55
        let x = onRight ? screen.width - hitW : 0
        let y = min(max(screen.height * CGFloat(yRatio)
                            - stripH / 2, 80),
                    screen.height - stripH - 84)
        let frame = CGRect(x: x, y: y,
                           width: hitW, height: stripH)
        guard frame != lastFrame else { return }
        lastFrame = frame
        window.frame = frame
        applyStyle()
    }


    private func applyStyle() {
        guard let window else { return }
        glass?.frame = CGRect(x: (hitW - stripW) / 2, y: 0,
                              width: stripW, height: stripH)
        let alpha = pref(StripKey.alpha, 1)
        glass?.alpha = min(alpha, 1)
        // Above 1 the slider adds tint instead, so the strip
        // can get more opaque than plain glass.
        glass?.contentView.backgroundColor = UIColor.label
            .withAlphaComponent(max(alpha - 1, 0) * 0.5)
        glass?.clipsToBounds = true
        glass?.layer.cornerRadius = pref(StripKey.radius, 10)
        if #available(iOS 26.0, *) {
            glass?.cornerConfiguration = .corners(
                radius: .fixed(pref(StripKey.radius, 10)))
        }
        button?.frame = window.bounds
    }

    private func closePanel() {
        panel?.isHidden = true
        panel?.rootViewController = nil
        panel = nil
    }

    @objc private func longPressed(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, panel == nil,
              let scene = window?.windowScene else { return }
        let visible = RunningApps.shared.liveEntries().filter {
            guard let view = $0.view else { return false }
            return !view.isHidden && view.alpha > 0.01 && view.window != nil
        }
        func order(_ app: RunningAppEntry) -> Int {
            guard let view = app.view else { return -1 }
            return view.superview?.subviews.firstIndex(of: view) ?? -1
        }
        let front = visible.max(by: { order($0) < order($1) })
        let sheet = IMControlSheetViewController()
        sheet.title = L10n.isChinese ? "设置" : "Settings"
        let controls = KeepAliveControls(front: front, multitask: multitaskSettings(in: scene))
        controls.addArrangedSubview(GlobalUpdateControls())
        let version = SheetUI.label("LCAdvancedBackground v\(LCABVersionString)", IMTheme.captionFont(), secondary: true)
        version.textAlignment = .center
        controls.addArrangedSubview(version)
        sheet.hostContent = controls

        // Keep the host's key window intact, including when LC has a modal open.
        let overlay = UIWindow(windowScene: scene)
        overlay.windowLevel = .alert - 1
        overlay.backgroundColor = .clear
        let presenter = UIViewController()
        presenter.view.backgroundColor = .clear
        overlay.rootViewController = presenter
        panel = overlay
        overlay.isHidden = false
        sheet.hostDidDismiss = { [weak self, weak overlay] in
            if self?.panel === overlay { self?.closePanel() }
        }
        let nav = UINavigationController(rootViewController: sheet)
        nav.modalPresentationStyle = .pageSheet
        nav.sheetPresentationController?.detents = [.medium(), .large()]
        nav.sheetPresentationController?.selectedDetentIdentifier = .large
        nav.sheetPresentationController?.prefersGrabberVisible = true
        nav.sheetPresentationController?.preferredCornerRadius = 24
        DispatchQueue.main.async { [weak self, weak presenter] in
            guard let presenter, let panel = self?.panel, presenter.view.window === panel else { return }
            presenter.present(nav, animated: true)
        }
    }

    private func multitaskSettings(in scene: UIWindowScene) -> UIView {
        let zh = L10n.isChinese
        let stack = SheetUI.column([
            SheetUI.label(zh ? "多任务" : "Multitasking", IMTheme.headlineFont()),
            SheetUI.label(zh ? "调整屏幕边缘的多任务细条" : "Customize the edge strip",
                          IMTheme.captionFont(), secondary: true)
        ], spacing: 6)

        let presets = StripShape.allCases
        let shapes = UISegmentedControl(items: presets.map { shape -> String in
            switch shape {
            case .square: return L10n.presetSquare
            case .circle: return L10n.presetCircle
            case .bar: return L10n.presetBar
            }
        })
        let current = StripShape.selection(in: defaults, width: Double(stripW),
                                          height: Double(stripH), radius: Double(pref(StripKey.radius, 10)))
        shapes.selectedSegmentIndex = presets.firstIndex(of: current) ?? 2
        shapes.accessibilityLabel = zh ? "细条形状" : "Strip shape"
        stack.addArrangedSubview(shapes)
        stack.setCustomSpacing(14, after: shapes)
        let rows: [(String, String, Double, Float, Float)] = [
            (L10n.width, StripKey.width, 20, 8, 48),
            (L10n.height, StripKey.height, 96, 44, 180),
            (L10n.opacity, StripKey.alpha, 1, 0.2, 1.8),
            (L10n.cornerRadius, StripKey.radius, 10, 0, 24)
        ]
        var fields: [(UISlider, UILabel)] = []
        for (title, key, def, lo, hi) in rows {
            let value = SheetUI.label("", IMTheme.captionFont(), secondary: true)
            let slider = UISlider()
            slider.minimumValue = lo
            slider.maximumValue = hi
            slider.accessibilityLabel = title
            slider.tintColor = IMTheme.accent()
            slider.addAction(UIAction { [weak self, weak slider, weak value] _ in
                guard let self, let slider else { return }
                let raw = Double(slider.value)
                self.defaults.set(raw, forKey: key)
                value?.text = Self.stripValue(raw, key: key)
                slider.accessibilityValue = value?.text
                self.positionWindow(in: scene)
                self.applyStyle()
            }, for: .valueChanged)
            let raw = Double(pref(key, def))
            slider.value = Float(raw)
            value.text = Self.stripValue(raw, key: key)
            slider.accessibilityValue = value.text
            fields.append((slider, value))
            stack.addArrangedSubview(SheetUI.row(SheetUI.label(title, IMTheme.bodyFont()), value))
            stack.addArrangedSubview(slider)
        }
        shapes.addAction(UIAction { [weak self, weak shapes] _ in
            guard let self, let index = shapes?.selectedSegmentIndex, presets.indices.contains(index) else { return }
            let preset = presets[index]
            preset.save(in: self.defaults)
            let (width, height, radius) = preset.dimensions
            let values = [StripKey.width: width, StripKey.height: height, StripKey.radius: radius]
            for ((_, key, _, _, _), (slider, label)) in zip(rows, fields) {
                guard let raw = values[key] else { continue }
                self.defaults.set(raw, forKey: key)
                slider.setValue(Float(raw), animated: true)
                label.text = Self.stripValue(raw, key: key)
                slider.accessibilityValue = label.text
            }
            self.positionWindow(in: scene)
            self.applyStyle()
        }, for: .valueChanged)

        let tint = UISwitch()
        tint.onTintColor = IMTheme.accent()
        tint.isOn = defaults.object(forKey: StripKey.tintButtons) as? Bool ?? true
        tint.accessibilityLabel = L10n.tintButtons
        tint.addAction(UIAction { [weak self, weak tint] _ in
            guard let tint else { return }
            self?.defaults.set(tint.isOn, forKey: StripKey.tintButtons)
            CardSwitcher.restyleWindowBars()
        }, for: .valueChanged)
        let tintText = SheetUI.column([
            SheetUI.label(L10n.tintButtons, IMTheme.bodyFont()),
            SheetUI.label(zh ? "小窗按钮跟随应用图标颜色" : "Use app icon colors for window buttons",
                          IMTheme.captionFont(), secondary: true)
        ])
        stack.addArrangedSubview(SheetUI.row(tintText, tint))
        return stack
    }

    private static func stripValue(_ raw: Double, key: String) -> String {
        key == StripKey.alpha ? "\(Int((raw * 100).rounded()))%" : "\(Int(raw.rounded())) pt"
    }

    @objc private func tapped() {
        // While the settings panel is open, tapping the strip
        // closes it instead of opening the switcher.
        if panel != nil {
            closePanel()
            return
        }
        guard let manager else { return }
        // Press feedback: quick squash, then open.
        if let window {
            UIView.animate(withDuration: 0.08, animations: {
                window.transform = CGAffineTransform(
                    scaleX: 0.92, y: 0.92)
            }, completion: { _ in
                window.transform = .identity
                window.isHidden = true
                CardSwitcher.shared.show(manager: manager)
            })
        } else {
            CardSwitcher.shared.show(manager: manager)
        }
    }

    @objc private func panned(_ gesture: UIPanGestureRecognizer) {
        guard panel == nil, let window else { return }
        let translation = gesture.translation(in: nil)
        switch gesture.state {
        case .began:
            isDragging = true
            lastFrame = .null
        case .changed:
            isDragging = true
            window.center = CGPoint(
                x: window.center.x + translation.x,
                y: window.center.y + translation.y)
            gesture.setTranslation(.zero, in: nil)
        case .ended, .cancelled:
            isDragging = false
            let screen = window.windowScene?.coordinateSpace.bounds
                ?? window.bounds
            let onRight = window.center.x > screen.width / 2
            defaults.set(onRight, forKey: sideKey)
            defaults.set(Double(window.center.y / screen.height),
                         forKey: yKey)
            guard let scene = window.windowScene else { return }
            UIView.animate(withDuration: 0.3, delay: 0,
                           usingSpringWithDamping: 0.8,
                           initialSpringVelocity: 0) {
                self.positionWindow(in: scene)
            }
        default:
            break
        }
    }

    static func makeGlass(radius: CGFloat) -> UIVisualEffectView {
        let v: UIVisualEffectView
        if #available(iOS 26.0, *) {
            v = UIVisualEffectView(
                effect: UIGlassEffect(style: .regular))
            v.cornerConfiguration = .corners(
                radius: .fixed(Double(radius)))
        } else {
            v = UIVisualEffectView(effect: UIBlurEffect(
                style: .systemThinMaterial))
            v.layer.cornerRadius = radius
            v.clipsToBounds = true
        }
        return v
    }

    static func dockView(of manager: NSObject) -> UIView? {
        for child in Mirror(reflecting: manager).children
        where child.label == "hostingController" {
            if let controller = child.value as? UIViewController {
                return controller.view
            }
        }
        return nil
    }
}
