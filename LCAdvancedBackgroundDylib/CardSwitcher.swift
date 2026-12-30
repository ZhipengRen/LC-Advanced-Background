import UIKit

/// Ring buffer of diagnostic lines (no Console access on
/// iPhone). Calls are commented out in release builds;
/// uncomment them to debug.
enum LCABLog {
    private(set) static var lines: [String] = []
    static func add(_ line: String) {
        NSLog("[LCAB] %@", line)
        lines.append(line)
        if lines.count > 8 { lines.removeFirst(lines.count - 8) }
    }
}

enum L10n {
    static var isChinese: Bool {
        Locale.preferredLanguages.first?
            .hasPrefix("zh") ?? false
    }
    static var clear: String { isChinese ? "清理" : "Clear" }
    static var clearAllTitle: String {
        isChinese ? "清理全部应用？" : "Close all apps?"
    }
    static func clearAllMessage(count: Int) -> String {
        isChinese
            ? "将关闭 \(count) 个运行中的多任务应用，未保存的状态会丢失。"
            : "This closes \(count) running multitask apps. "
                + "Unsaved state will be lost."
    }
    static var cancel: String { isChinese ? "取消" : "Cancel" }
    static var closeAll: String {
        isChinese ? "全部关闭" : "Close All"
    }
    static var width: String { isChinese ? "宽度" : "Width" }
    static var height: String { isChinese ? "高度" : "Height" }
    static var opacity: String {
        isChinese ? "透明度" : "Opacity"
    }
    static var presetSquare: String {
        isChinese ? "方块" : "Square"
    }
    static var presetCircle: String {
        isChinese ? "圆形" : "Circle"
    }
    static var presetBar: String { isChinese ? "长条" : "Bar" }
    static var tintButtons: String {
        isChinese ? "按钮取色" : "Icon Tint"
    }
    static var cornerRadius: String {
        isChinese ? "圆角" : "Corner Radius"
    }
}


// LC高级后台 — iOS-style card switcher for running multitask
// windows. Tap a card to switch, swipe up to close it,
// or tap outside the cards to return to LiveContainer.
final class CardSwitcher: NSObject, UIScrollViewDelegate,
                          UIGestureRecognizerDelegate {
    static let shared = CardSwitcher()
    private(set) var isOpen = false

    private var window: UIWindow?
    // Remote scene layers can route touches outside UIKit. Keep the entire
    // gesture surface in a higher window containing no remote content.
    private var inputWindow: UIWindow?
    private weak var cardCanvas: UIView?
    private let blockedViews = NSHashTable<UIView>.weakObjects()

    func blockGuestInput(_ view: UIView?) {
        guard inputWindow != nil, let view, view.isUserInteractionEnabled else { return }
        blockedViews.add(view)
        view.isUserInteractionEnabled = false
    }

    private var manager: NSObject?
    private weak var rootViewController: UIViewController?
    private var scrollView: UIScrollView?
    private weak var draggedCard: SwitcherCardView?
    private weak var clearButton: UIButton?
    private var headerIcon: UIImageView?
    private var headerLabel: UILabel?
    private var cards: [SwitcherCardView] = []
    private var entries: [RunningAppEntry] = []

    private override init() { super.init() }


    // Leave LC on its home screen before suspension. Transient inactivity
    // (e.g. Control Center) does not send this scene into the background.
    @objc private func sceneBackgrounded(_ notification: Notification) {
        returnToLC(animated: false)
    }

    // MARK: - Presentation

    func show(manager: NSObject) {
        guard window == nil else { return }
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene }).first else { return }
        self.manager = manager
        isOpen = true

        let window = UIWindow(windowScene: scene)
        window.windowLevel = UIWindow.Level(
            rawValue: UIWindow.Level.alert.rawValue + 1)
        window.backgroundColor = .clear

        let viewController = SwitcherViewController()
        viewController.onLayout = { [weak self] bounds in
            self?.layout(bounds: bounds)
        }
        window.rootViewController = viewController
        rootViewController = viewController
        self.window = window
        NotificationCenter.default.addObserver(
            self, selector: #selector(sceneBackgrounded(_:)),
            name: UIScene.didEnterBackgroundNotification, object: scene)

        window.isUserInteractionEnabled = false
        let input = SwitcherInputWindow(windowScene: scene)
        input.windowLevel = window.windowLevel + 1
        input.backgroundColor = .clear
        // Make the transparent window a solid hit target for the compositor.
        if input.layer.responds(to: NSSelectorFromString("setHitTestsAsOpaque:")) {
            input.layer.setValue(true, forKey: "hitTestsAsOpaque")
        }
        let controls = SwitcherViewController()
        controls.view.backgroundColor = .clear
        input.rootViewController = controls
        inputWindow = input

        let live = RunningApps.shared.liveEntries()
        live.forEach { blockGuestInput($0.view) }
        func zOrder(_ entry: RunningAppEntry) -> Int {
            guard let view = entry.view, !view.isHidden,
                  view.alpha > 0.01, view.window != nil
            else { return -1 }
            return view.superview?.subviews
                .firstIndex(of: view) ?? -1
        }
        let visible = live.filter { zOrder($0) >= 0 }
        let frontID = visible.filter {
            $0.view.map(Self.isMaximized) == true
        }.max { zOrder($0) < zOrder($1) }?.uuid
        // LC can restore an existing window without registering it again.
        // Sync recency before rebuilding cards, even for window-only restores.
        if let activeID = frontID ?? visible.max(by: {
            zOrder($0) < zOrder($1)
        })?.uuid {
            RunningApps.shared.promote(uuid: activeID)
        }
        buildUI(in: viewController.view, controls: controls.view)
        present(window, viewController, frontID: frontID)
    }

    private func present(_ window: UIWindow, _ viewController: UIViewController,
                         frontID: String?) {
        // Size the scroll area in the visible scene before calculating
        // the card stride and scroll range. No thumbnail read delays layout.
        inputWindow?.isHidden = false
        window.isHidden = false
        viewController.view.layoutIfNeeded()
        rebuildCards()
        viewController.view.layoutIfNeeded()
        viewController.view.alpha = 0
        UIView.animate(withDuration: 0.25, delay: 0,
                       options: .allowUserInteraction) {
            viewController.view.alpha = 1
        }
        // Animate the actual card so there is no second image to hand off
        // when the spring finishes. The scroll view allows overflow.
        if !UIAccessibility.isReduceMotionEnabled {
            viewController.view.layoutIfNeeded()
            for (i, card) in cards.enumerated() {
                let base = card.transform
                if card.entryUUID == frontID, card.hasLivePreview,
                   let expanded = card.expandedTransform(in: viewController.view) {
                    card.transform = expanded
                    card.innerView.layer.cornerRadius = 0
                    UIView.animate(
                        withDuration: 0.38, delay: 0,
                        usingSpringWithDamping: 0.9,
                        initialSpringVelocity: 0,
                        options: .allowUserInteraction) {
                            card.transform = base
                            card.innerView.layer.cornerRadius = 28
                        }
                    continue
                }
                card.alpha = 0
                card.transform = base.translatedBy(x: 0, y: 24)
                UIView.animate(
                    withDuration: 0.35,
                    delay: Double(i) * 0.04,
                    usingSpringWithDamping: 0.85,
                    initialSpringVelocity: 0,
                    options: .allowUserInteraction) {
                    card.alpha = 1
                    card.transform = base
                }
            }
        }
    }

    func dismiss(animated: Bool = true) {
        guard let window else { return }
        // Keep the shield up through the last frame of the dismissal.
        inputWindow?.rootViewController?.view.isUserInteractionEnabled = false
        let finish = {
            window.isHidden = true
            if self.window === window {
                NotificationCenter.default.removeObserver(
                    self, name: UIScene.didEnterBackgroundNotification, object: window.windowScene)
                self.scrollView?.delegate = nil
                self.draggedCard = nil
                self.inputWindow?.isHidden = true
                self.inputWindow = nil
                for view in self.blockedViews.allObjects {
                    view.isUserInteractionEnabled = true
                }
                self.blockedViews.removeAllObjects()
                self.isOpen = false
                self.window = nil
                self.cardCanvas = nil
                self.cards = []
                self.entries = []
                self.scrollView = nil
            }
        }
        guard animated else {
            finish()
            return
        }
        UIView.animate(withDuration: 0.2, animations: {
            window.rootViewController?.view.alpha = 0
            self.inputWindow?.rootViewController?.view.alpha = 0
        }, completion: { _ in finish() })
    }

    private func buildUI(in root: UIView, controls: UIView) {
        let blur = UIVisualEffectView(
            effect: UIBlurEffect(style: .systemUltraThinMaterial))
        blur.frame = root.bounds
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        root.addSubview(blur)
        let dim = UIView()
        dim.backgroundColor = UIColor.black.withAlphaComponent(0.12)
        dim.frame = root.bounds
        dim.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        dim.isUserInteractionEnabled = false
        root.addSubview(dim)

        let headerIcon = UIImageView()
        headerIcon.contentMode = .scaleAspectFit
        headerIcon.layer.cornerRadius = 7
        headerIcon.layer.masksToBounds = true
        root.addSubview(headerIcon)
        self.headerIcon = headerIcon

        let headerLabel = UILabel()
        headerLabel.textColor = .white
        headerLabel.font = .systemFont(ofSize: 19, weight: .semibold)
        root.addSubview(headerLabel)
        self.headerLabel = headerLabel


        let canvas = UIView()
        root.addSubview(canvas)
        cardCanvas = canvas

        let scrollView = SwitcherScrollView()
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delaysContentTouches = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.decelerationRate = .fast
        scrollView.delegate = self
        scrollView.clipsToBounds = false
        controls.addSubview(scrollView)
        self.scrollView = scrollView
        // The same scroll surface covers the entire window. Cards are
        // visual only, so no child gesture can swallow a horizontal swipe.
        let tap = UITapGestureRecognizer(target: self, action: #selector(surfaceTapped(_:)))
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(surfaceHeld(_:)))
        let vertical = UIPanGestureRecognizer(target: self, action: #selector(surfacePanned(_:)))
        for gesture in [tap, hold, vertical] as [UIGestureRecognizer] {
            gesture.delegate = self
            scrollView.addGestureRecognizer(gesture)
        }
        scrollView.panGestureRecognizer.require(toFail: vertical)
        tap.require(toFail: hold)

        var config: UIButton.Configuration
        if #available(iOS 26.0, *) { config = .glass() }
        else { config = .gray() }
        config.cornerStyle = .capsule
        config.image = UIImage(systemName: "trash")?
            .withTintColor(.systemRed, renderingMode: .alwaysOriginal)
        config.title = L10n.clear
        config.imagePlacement = .top
        config.imagePadding = 2
        config.baseForegroundColor = .systemRed
        config.titleTextAttributesTransformer =
            UIConfigurationTextAttributesTransformer { attributes in
                var attributes = attributes
                attributes.font = .systemFont(ofSize: 11, weight: .medium)
                return attributes
            }
        let clearButton = UIButton(configuration: config)
        clearButton.tintColor = .systemRed
        clearButton.addTarget(self, action: #selector(clearAllTapped),
                              for: .touchUpInside)
        clearButton.translatesAutoresizingMaskIntoConstraints = false
        self.clearButton = clearButton
        scrollView.addSubview(clearButton)
        NSLayoutConstraint.activate([
            clearButton.centerXAnchor.constraint(equalTo: controls.centerXAnchor),
            clearButton.bottomAnchor.constraint(
                equalTo: controls.safeAreaLayoutGuide.bottomAnchor, constant: -14),
            clearButton.widthAnchor.constraint(equalToConstant: 88),
            clearButton.heightAnchor.constraint(equalToConstant: 56)
        ])
    }

    private func rebuildCards() {
        guard let scrollView else { return }
        let savedOffset = scrollView.contentOffset
        cards.forEach { $0.removeFromSuperview() }
        entries = RunningApps.shared.liveEntries()
        cards = entries.map { entry in
            let card = SwitcherCardView(entry: entry)
            card.onHold = { [weak self] in
                self?.toggleWindowMode(entry)
            }
            card.onTap = { [weak self] in self?.switchTo(entry, hero: true) }
            card.onClose = { [weak self] in self?.close(entry) }
            card.onPanEnded = { [weak self] in
                self?.updateScrollEffects()
            }
            card.isLocked = Self.locked.contains(entry.uuid)
            card.onLock = { [weak card] in
                Self.locked.formSymmetricDifference([entry.uuid])
                card?.isLocked = Self.locked.contains(entry.uuid)
            }
            cardCanvas?.addSubview(card)
            return card
        }
        if let bounds = rootViewController?.view.bounds {
            layout(bounds: bounds)
        }
        // Clamp the browsing position after a card closes.
        let maxOffsetX = max(
            scrollView.contentSize.width - scrollView.bounds.width, 0)
        scrollView.contentOffset = CGPoint(
            x: min(max(savedOffset.x, 0), maxOffsetX), y: 0)
        updateScrollEffects()
    }

    private var cardSize: CGSize {
        guard let bounds = rootViewController?.view.bounds
        else { return CGSize(width: 280, height: 520) }
        let ratio = bounds.height / max(bounds.width, 1)
        let h = min(bounds.height * 0.6,
                    bounds.width * 0.7 * ratio)
        return CGSize(width: h / ratio, height: h)
    }


    private func layout(bounds: CGRect) {
        guard let scrollView else { return }
        let size = cardSize
        // Stacked like the iOS switcher: cards overlap, the
        // centered one sits exactly in the middle on top.
        let stride = size.width * 0.80
        let sideInset = (bounds.width - size.width) / 2
        let scrollY = (bounds.height - size.height) / 2 - 24
        scrollView.frame = bounds
        cardCanvas?.frame = bounds
        for (index, card) in cards.enumerated() {
            // bounds + center, never frame: setting frame on a
            // card already scaled by updateScrollEffects makes
            // UIKit inflate bounds to cancel the scale, so side
            // cards looked the same size as the centered one.
            card.bounds = CGRect(origin: .zero, size: size)
            card.center = CGPoint(
                x: sideInset + CGFloat(index) * stride
                    + size.width / 2,
                y: scrollY + size.height / 2)
        }
        scrollView.contentSize = CGSize(
            width: sideInset * 2 + size.width
                + CGFloat(max(cards.count - 1, 0)) * stride,
            height: bounds.height)
        cardCanvas?.bounds.origin = scrollView.contentOffset

        layoutHeader(bounds: bounds)
    }

    private func layoutHeader(bounds: CGRect) {
        let headerY = (bounds.height - cardSize.height) / 2 - 24 - 52
        headerLabel?.sizeToFit()
        let labelWidth = headerLabel?.bounds.width ?? 0
        let headerWidth = 28 + 10 + labelWidth
        headerIcon?.frame = CGRect(
            x: (bounds.width - headerWidth) / 2, y: headerY,
            width: 28, height: 28)
        headerLabel?.frame = CGRect(
            x: (bounds.width - headerWidth) / 2 + 38, y: headerY,
            width: labelWidth, height: 28)
    }

    // MARK: - Scroll effects (iOS switcher feel)

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        cardCanvas?.bounds.origin = scrollView.contentOffset
        updateScrollEffects()
    }

    // Separate the two passing cards before their stacking order flips.
    // Both curves have zero slope at rest, including when reversing a swipe.
    private static func scrollPose(offset: CGFloat, width: CGFloat)
        -> (transform: CGAffineTransform, depth: CGFloat, shadow: Float) {
        let distance = abs(offset) / (width * 0.80)
        let t = min(distance, 1)
        let eased = t * t * (3 - 2 * t)
        let scale = 1 - 0.04 * eased
        let pulse = 4 * t * (1 - t)
        let spread = pulse * pulse
        // At halfway, center spacing is 1.00 widths and each card is
        // 0.98 wide. Fade the overlapping shadows out at the same point.
        let shift = (offset < 0 ? -1 : 1) * width * 0.10 * spread
        let transform = CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
                                          tx: shift, ty: 0)
        return (transform, 100 / (1 + distance * 0.1), Float(0.45 * (1 - spread)))
    }

    private func updateScrollEffects() {
        guard let scrollView, let first = cards.first, first.bounds.width > 0 else { return }
        let centerX = min(max(scrollView.contentOffset.x + scrollView.bounds.width / 2,
                              first.center.x), cards.last?.center.x ?? first.center.x)
        var nearestIndex = 0
        var nearestDistance = CGFloat.greatestFiniteMagnitude
        for (index, card) in cards.enumerated() {
            let offset = card.center.x - centerX
            let distance = abs(offset)
            let pose = Self.scrollPose(offset: offset, width: first.bounds.width)
            card.transform = pose.transform
            card.alpha = 1
            card.layer.zPosition = pose.depth
            card.layer.shadowOpacity = pose.shadow
            if distance < nearestDistance {
                nearestDistance = distance
                nearestIndex = index
            }
        }
        if entries.indices.contains(nearestIndex) {
            let entry = entries[nearestIndex]
            if headerLabel?.text != entry.name {
                headerLabel?.text = entry.name
                headerIcon?.image = AppIconLoader.icon(
                    appName: entry.name)
                if let bounds = rootViewController?.view.bounds {
                    layoutHeader(bounds: bounds)
                }
            }
        }
    }

    func scrollViewWillEndDragging(
        _ scrollView: UIScrollView,
        withVelocity velocity: CGPoint,
        targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        guard let card = cards.first, card.bounds.width > 0 else { return }
        // Card i is centered exactly at contentOffset i*stride
        // (sideInset positions the first card in the middle).
        let stride = card.bounds.width * 0.80
        let index = max(0, min(cards.count - 1,
            Int((targetContentOffset.pointee.x / stride).rounded())))
        targetContentOffset.pointee.x = CGFloat(index) * stride
    }

    // The canvas and scroll view share bounds, including their horizontal
    // offset. Test the visual frames in content coordinates exactly once.
    private func card(at point: CGPoint) -> SwitcherCardView? {
        cards.filter { $0.alpha > 0.01 && $0.frame.contains(point) }
            .max { $0.layer.zPosition < $1.layer.zPosition }
    }

    func gestureRecognizer(_ gesture: UIGestureRecognizer,
                           shouldReceive touch: UITouch) -> Bool {
        guard let clearButton, let view = touch.view else { return true }
        return !view.isDescendant(of: clearButton)
    }

    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let pan = gesture as? UIPanGestureRecognizer else { return true }
        let delta = pan.translation(in: scrollView)
        let direction = delta == .zero ? pan.velocity(in: scrollView) : delta
        guard abs(direction.y) > abs(direction.x) else { return false }
        let point = pan.location(in: scrollView)
        draggedCard = card(at: CGPoint(x: point.x - delta.x, y: point.y - delta.y))
        return draggedCard != nil
    }

    @objc private func surfaceTapped(_ tap: UITapGestureRecognizer) {
        guard isOpen else { return }
        if let target = card(at: tap.location(in: scrollView)) {
            target.onTap?()
        } else {
            returnToLC(animated: true)
        }
    }

    @objc private func surfaceHeld(_ hold: UILongPressGestureRecognizer) {
        guard hold.state == .began, isOpen else { return }
        card(at: hold.location(in: scrollView))?.onHold?()
    }

    @objc private func surfacePanned(_ pan: UIPanGestureRecognizer) {
        draggedCard?.cardPanned(pan)
        if pan.state == .ended || pan.state == .cancelled || pan.state == .failed {
            draggedCard = nil
        }
    }

    // MARK: - Actions

    private func returnToLC(animated: Bool) {
        guard isOpen else { return }
        Self.pinnedFrontUUID = nil
        let visible = RunningApps.shared.liveEntries()
            .compactMap { $0.view }
            .filter { !$0.isHidden }
        UIView.performWithoutAnimation {
            let minimize = NSSelectorFromString("minimizeAllWindowsWithExcept:")
            if let manager, manager.responds(to: minimize) {
                _ = manager.perform(minimize, with: nil)
            }
            // Reveal LC before fading the switcher. Also works on
            // hosts without the minimize-all selector.
            for view in visible {
                view.layer.removeAllAnimations()
                view.isHidden = true
                view.transform = .identity
                view.alpha = 1
            }
        }
        dismiss(animated: animated)
    }

    /// Long press on a card: switch to the app and flip it
    /// between full screen and a resizable window.
    private func toggleWindowMode(_ entry: RunningAppEntry) {
        let maximize = NSSelectorFromString("maximizeWindow")
        guard let view = entry.view,
              let controller = Self.controller(of: view),
              controller.responds(to: maximize) else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let wasMax = Self.isMaximized(view)
        if wasMax, let window = view.window {
            // Land the upstream frame animation directly in
            // a free cascade slot: originalFrame origin is
            // proportional (upstream multiplies by the safe
            // frame size), size is in points.
            let maxF = window.frame.inset(by: window.safeAreaInsets)
            let size = maxF.width > maxF.height
                ? CGSize(width: 480, height: 364)
                : CGSize(width: 320, height: 524)
            let slot = Self.slotFrame(
                for: entry, size: size, window: window)
            controller.setValue(NSValue(cgRect: CGRect(
                x: slot.minX / maxF.width,
                y: slot.minY / maxF.height,
                width: size.width, height: size.height)),
                forKey: "originalFrame")
        }
        switchTo(entry)
        if wasMax {
            // Shrink frame animation looked bad on device
            // (guest scene resizes lag the frame); keep the
            // old instant placement with a fade-in. Maximize
            // keeps the upstream frame animation.
            view.alpha = 0
            UIView.performWithoutAnimation {
                _ = controller.perform(maximize)
            }
            Self.finishShrink(controller, entry: entry)
        } else {
            _ = controller.perform(maximize)
        }
    }

    /// First free diagonal cascade slot (top-left to
    /// bottom-right) so new windows do not stack exactly on
    /// existing ones. Manually moved windows never relocate.
    static func slotFrame(for entry: RunningAppEntry,
                          size: CGSize,
                          window: UIWindow) -> CGRect {
        let maxF = window.frame.inset(by: window.safeAreaInsets)
        let others = RunningApps.shared.liveEntries()
            .compactMap { $0.view }
            .filter {
                $0 !== entry.view && !$0.isHidden
                    && !isMaximized($0)
            }
        let frames = (0..<4).map { i in
            CGRect(
                x: maxF.minX
                    + (maxF.width - size.width) * CGFloat(i) / 3,
                y: min(maxF.minY + 40 + CGFloat(i) * 50,
                       maxF.maxY - size.height),
                width: size.width, height: size.height)
        }
        return frames.first { f in
            !others.contains {
                hypot($0.center.x - f.midX,
                      $0.center.y - f.midY) < 30
            }
        } ?? frames[others.count % frames.count]
    }

    /// After dragging a floating window, snap it to a screen
    /// edge when released within reach of one.
    static func snapToEdge(_ controller: NSObject) {
        guard let vc = controller as? UIViewController,
              let view = vc.view, let window = view.window,
              !isMaximized(view) else { return }
        let safe = window.frame.inset(by: window.safeAreaInsets)
        let threshold: CGFloat = 28
        var frame = view.frame
        if abs(frame.minX - safe.minX) < threshold {
            frame.origin.x = safe.minX
        } else if abs(frame.maxX - safe.maxX) < threshold {
            frame.origin.x = safe.maxX - frame.width
        }
        if abs(frame.minY - safe.minY) < threshold {
            frame.origin.y = safe.minY
        } else if abs(frame.maxY - safe.maxY) < threshold {
            frame.origin.y = safe.maxY - frame.height
        }
        guard frame != view.frame else { return }
        UIView.animate(
            withDuration: 0.25, delay: 0,
            usingSpringWithDamping: 0.85,
            initialSpringVelocity: 0,
            options: .allowUserInteraction,
            animations: { view.frame = frame },
            completion: { _ in
                _ = controller.perform(NSSelectorFromString(
                    "updateOriginalFrame"))
            })
    }

    /// Re-apply window bar styling to all windowed apps
    /// (tint toggle changes take effect immediately).
    static func restyleWindowBars() {
        for entry in RunningApps.shared.liveEntries() {
            guard let view = entry.view, !isMaximized(view),
                  let controller = controller(of: view)
            else { continue }
            styleWindowBar(controller, entry: entry)
        }
    }

    /// The bar height can stay 0 if the layout refresh ran
    /// before isMaximized flipped at animation end; repair
    /// it on the strip's refresh tick. Also styles windows
    /// opened without default-maximize.
    private static var barVerified = Set<String>()

    static func clearBarVerified(_ uuid: String) {
        barVerified.remove(uuid)
    }

    /// Style a window's bar as soon as it exists (registration,
    /// shrink) instead of waiting for the strip tick; with
    /// several floating windows the tick queue made bars
    /// appear noticeably late.
    private static var kvoKey: UInt8 = 0

    static func styleBarNow(_ entry: RunningAppEntry) {
        guard let view = entry.view,
              let controller = controller(of: view)
        else { return }
        // Shrinking flips isMaximized in the animation
        // completion and upstream never refreshes the bar
        // then; react the moment it flips instead of waiting
        // for the strip tick.
        if objc_getAssociatedObject(controller, &kvoKey) == nil {
            objc_setAssociatedObject(
                controller, &kvoKey, true,
                .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            controller.addObserver(
                MaximizedObserver.shared,
                forKeyPath: "isMaximized",
                options: [.new], context: nil)
        }
        styleWindowBar(controller, entry: entry)
    }

    static func syncWindowBar(_ entry: RunningAppEntry) {
        guard let view = entry.view, !view.isHidden,
              view.alpha > 0.99, !isMaximized(view),
              let controller = controller(of: view),
              let bar = controller.value(forKey: "navigationBar")
                  as? UINavigationBar
        else { return }
        // Verified bars need no per-tick layout checks; the
        // checks themselves (layoutIfNeeded, restyle) can
        // re-layout the guest scene and redraw it.
        if barVerified.contains(entry.uuid),
           !bar.isHidden, bar.frame.height >= 1 {
            return
        }
        if bar.isHidden || bar.frame.height < 1 {
            _ = controller.perform(NSSelectorFromString(
                "updateVerticalConstraints"))
            // lastZAction = "bar " + entry.name + " " + timeStamp()
            styleWindowBar(controller, entry: entry)
        } else {
            let nav = controller.value(forKey: "navigationItem")
                as? UINavigationItem
            let items = (nav?.leftBarButtonItems ?? [])
                + (nav?.rightBarButtonItems ?? [])
            var missing = !items.contains {
                $0.customView?.window != nil
            }
            if missing {
                // May just be unlaid-out; check again before
                // paying for a full restyle.
                bar.setNeedsLayout()
                bar.layoutIfNeeded()
                missing = !items.contains {
                    $0.customView?.window != nil
                }
            }
            if objc_getAssociatedObject(
                controller, &styledKey) == nil {
                styleWindowBar(controller, entry: entry)
            } else if missing {
                // Styled once but buttons not on screen:
                // retry a few times, then give up loudly
                // instead of restyling every tick forever.
                let now = Date()
                var state = barRetry[entry.uuid]
                    ?? (count: 0, last: .distantPast)
                guard state.count < 10,
                      now.timeIntervalSince(state.last) >= 0.25
                else {
                    if state.count == 10 {
                        // LCABLog.add("bar buttons missing: \(entry.name)")
                        state.count = 11
                        barRetry[entry.uuid] = state
                    }
                    return
                }
                state.count += 1
                state.last = now
                barRetry[entry.uuid] = state
                styleWindowBar(controller, entry: entry)
            } else {
                barRetry[entry.uuid] = nil
                barVerified.insert(entry.uuid)
            }
        }
    }

    private static func finishShrink(_ controller: NSObject,
                                     entry: RunningAppEntry,
                                     tries: Int = 10) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            guard let view = entry.view else { return }
            if isMaximized(view), tries > 0 {
                finishShrink(controller, entry: entry,
                             tries: tries - 1)
                return
            }
            guard !isMaximized(view) else { return }
            // Placement already landed in its slot; settle
            // z-order and the bar while still transparent,
            // then fade in. switchTo kept old floating
            // windows above this one while it was still
            // full-screen.
            view.superview?.bringSubviewToFront(view)
            _ = controller.perform(NSSelectorFromString(
                "updateVerticalConstraints"))
            styleWindowBar(controller, entry: entry)
            UIView.animate(withDuration: 0.18) {
                view.alpha = 1
            }
        }
    }

    static func controller(of view: UIView?) -> NSObject? {
        let sel = NSSelectorFromString("_viewDelegate")
        guard let view, view.responds(to: sel) else { return nil }
        return view.perform(sel)?.takeUnretainedValue() as? NSObject
    }

    static func isMaximized(_ view: UIView) -> Bool {
        guard let controller = controller(of: view)
        else { return true }
        return (controller.value(forKey: "isMaximized")
            as? Bool) ?? true
    }

    /// Button tint from the icon's edge (background) color;
    /// neutral icons fall back to label.
    private static var tintCache: [String: UIColor] = [:]

    private static func tint(for icon: UIImage,
                             name: String) -> UIColor {
        if let cached = tintCache[name] { return cached }
        let color = computeTint(for: icon)
        tintCache[name] = color
        return color
    }

    private static func computeTint(for icon: UIImage) -> UIColor {
        let n = 12
        var px = [UInt8](repeating: 0, count: n * n * 4)
        guard let cg = icon.cgImage,
              let ctx = CGContext(
                  data: &px, width: n, height: n,
                  bitsPerComponent: 8, bytesPerRow: n * 4,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo
                      .premultipliedLast.rawValue)
        else { return .label }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
        var r = 0, g = 0, b = 0, count = 0
        for y in 0..<n {
            for x in 0..<n
            where x <= 1 || y <= 1 || x >= n - 2 || y >= n - 2 {
                let i = (y * n + x) * 4
                guard px[i + 3] > 200 else { continue }
                r += Int(px[i]); g += Int(px[i + 1])
                b += Int(px[i + 2]); count += 1
            }
        }
        guard count > 0 else { return .label }
        let d = CGFloat(count * 255)
        var h: CGFloat = 0, sat: CGFloat = 0
        var v: CGFloat = 0, a: CGFloat = 0
        UIColor(red: CGFloat(r) / d, green: CGFloat(g) / d,
                blue: CGFloat(b) / d, alpha: 1)
            .getHue(&h, saturation: &sat, brightness: &v,
                    alpha: &a)
        guard sat > 0.15, v > 0.2 else { return .label }
        return UIColor(red: CGFloat(r) / d,
                       green: CGFloat(g) / d,
                       blue: CGFloat(b) / d, alpha: 1)
    }

    private static var styledKey: UInt8 = 0
    private static var barRetry:
        [String: (count: Int, last: Date)] = [:]
    private static var paused = Set<String>()
    /// Cards protected from clear-all (pull down to toggle).
    /// In-memory only; single swipe-up still closes.
    static var locked = Set<String>()

    /// Window bar: app icon on the left instead of the
    /// centered name; three independent glass buttons.
    private static func styleWindowBar(_ controller: NSObject,
                                       entry: RunningAppEntry) {
        guard let vc = controller as? UIViewController else { return }
        // Upstream declares its own navigationItem property;
        // read it via KVC so styling and the missing-check in
        // syncWindowBar look at the same object.
        guard let nav = controller.value(forKey: "navigationItem")
            as? UINavigationItem else { return }
        let icon = AppIconLoader.icon(appName: entry.name)
        if #available(iOS 26.0, *) {
            let items = (nav.leftBarButtonItems ?? [])
                + (nav.rightBarButtonItems ?? [])
            let tintOn = UserDefaults.standard.object(
                forKey: StripKey.tintButtons) as? Bool ?? true
            let base = tintOn
                ? (icon.map { tint(for: $0, name: entry.name) } ?? .label)
                : .black
            let color = base.resolvedColor(
                with: (controller as? UIViewController)?.traitCollection ?? .current)
            for item in items {
                guard let action = item.action else { continue }
                var config = UIButton.Configuration.glass()
                config.image = item.image?
                    .withTintColor(color,
                                   renderingMode: .alwaysOriginal)
                config.contentInsets = .zero
                config.cornerStyle = .capsule
                let button = UIButton(configuration: config)
                button.widthAnchor.constraint(
                    equalToConstant: 34).isActive = true
                button.heightAnchor.constraint(
                    equalToConstant: 34).isActive = true
                button.addAction(UIAction {
                    [weak target = item.target] _ in
                    guard let target else { return }
                    UIApplication.shared.sendAction(
                        action, to: target, from: nil, for: nil)
                }, for: .touchUpInside)
                item.hidesSharedBackground = true
                item.customView = button
            }
        }
        // Bottom-bar mode puts buttons on the left; only add
        // the icon when buttons are on the right (top bar).
        if nav.rightBarButtonItems != nil, let icon {
            // Icon doubles as the official title-menu entry
            // (PiP lives there); clearing the title without
            // this would leave the menu unreachable. Bottom-bar
            // mode has no icon and keeps title + menu as-is.
            let button = UIButton(type: .custom)
            button.setBackgroundImage(icon, for: .normal)
            button.layer.cornerRadius = 7
            button.clipsToBounds = true
            button.widthAnchor.constraint(
                equalToConstant: 28).isActive = true
            button.heightAnchor.constraint(
                equalToConstant: 28).isActive = true
            button.showsMenuAsPrimaryAction = true
            button.menu = UIMenu(children: [
                UIDeferredMenuElement.uncached { [weak nav] done in
                    done(nav?.titleMenuProvider?([])?.children ?? [])
                }
            ])
            let item = UIBarButtonItem(customView: button)
            if #available(iOS 26.0, *) {
                item.hidesSharedBackground = true
            }
            nav.leftBarButtonItem = item
            vc.title = nil
            nav.title = nil
        }
        // Reload the items so the bar actually picks up the
        // custom views, and mark this controller styled so
        // syncWindowBar stops guessing from bar geometry.
        let left = nav.leftBarButtonItems
        let right = nav.rightBarButtonItems
        nav.leftBarButtonItems = nil
        nav.rightBarButtonItems = nil
        nav.leftBarButtonItems = left
        nav.rightBarButtonItems = right
        objc_setAssociatedObject(
            controller, &styledKey, true,
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }


    /// Windowed apps float above full-screen ones until the
    /// user minimizes them manually (upstream minimize/PiP set
    /// view.isHidden). Keep the actual z-order, not the
    /// recency list: tapping a window raises it without
    /// updating that list.
    /// App maximized from its own window bar: stays above
    /// floating windows until a card switch, minimize, or
    /// shrink clears it. Card-switched full-screen apps have
    /// no pin and sit below floating windows.
    static var pinnedFrontUUID: String?
    static var lastThumbPixels = ""
    static var mirrorStatus = ""
    static var lastCardSwitchUUID: String?
    static var lastCardSwitchAt: Date?
    static var lastZAction = ""
    static func timeStamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: Date())
    }

    static func raiseFloatingWindows() {
        let entries = RunningApps.shared.liveEntries()
        let views = entries.compactMap { $0.view }
        guard let host = views.first?.superview else { return }
        func visible(_ v: UIView) -> Bool {
            views.contains(v) && !v.isHidden && v.alpha > 0.1
        }
        let floating = host.subviews.filter {
            visible($0) && !isMaximized($0)
        }
        if let lowest = floating.first,
           let i = host.subviews.firstIndex(of: lowest) {
            let covering = host.subviews.dropFirst(i + 1)
                .filter { visible($0) && isMaximized($0) }
            if !covering.isEmpty {
                // Move the covering full-screen views below
                // the floating windows instead of raising the
                // floating ones: reordering a floating guest
                // makes its content redraw bottom-up, while
                // the full-screen app absorbing the reorder
                // is barely noticeable.
                UIView.performWithoutAnimation {
                    covering.forEach {
                        host.insertSubview($0, belowSubview: lowest)
                    }
                }
                /* diagnostics
                let names = entries
                    .filter { $0.view.map(covering.contains) ?? false }
                    .map(\.name).joined(separator: ",")
                lastZAction = "lower " + names + " "
                    + Self.timeStamp()
                */
            }
        }
        if let pin = pinnedFrontUUID {
            if let entry = entries.first(where: { $0.uuid == pin }),
               let view = entry.view, visible(view),
               isMaximized(view) {
                if host.subviews.last !== view {
                    UIView.performWithoutAnimation {
                        host.bringSubviewToFront(view)
                    }
                    // lastZAction = "pin " + entry.name + " "
                    //     + Self.timeStamp()
                }
            } else {
                pinnedFrontUUID = nil
            }
        }
    }

    /// Switching back to a PiP app: stop PiP first, otherwise
    /// unhiding can leave a blank/stuck window.
    private static func isPiP(_ controller: NSObject) -> Bool {
        let check = NSSelectorFromString("isPiPWithDecoratedVC:")
        guard let cls = NSClassFromString("PiPManager") as AnyObject?,
              cls.responds(to: NSSelectorFromString("shared")),
              let pip = cls.perform(NSSelectorFromString("shared"))?
                  .takeUnretainedValue() as? NSObject,
              pip.responds(to: check)
        else { return false }
        typealias Fn = @convention(c)
            (AnyObject, Selector, AnyObject) -> Bool
        return unsafeBitCast(pip.method(for: check), to: Fn.self)(
            pip, check, controller)
    }

    /// Minimized windows keep their scene foreground upstream,
    /// so video keeps playing audio. Flip the scene to
    /// background while hidden (never for PiP), restore on
    /// return. Called on the strip refresh tick.
    static func syncForeground(_ entry: RunningAppEntry) {
        let update = NSSelectorFromString("updateSettingsWithBlock:")
        guard let view = entry.view,
              let c = controller(of: view),
              c.responds(to: NSSelectorFromString("appSceneVC")),
              let app = c.value(forKey: "appSceneVC") as? NSObject,
              app.responds(to: NSSelectorFromString("presenter")),
              let presenter = app.value(forKey: "presenter")
                  as? NSObject,
              presenter.responds(to: NSSelectorFromString("scene")),
              let scene = presenter.value(forKey: "scene")
                  as? NSObject,
              scene.responds(to: NSSelectorFromString("settings")),
              let settings = scene.value(forKey: "settings")
                  as? NSObject,
              settings.responds(
                  to: NSSelectorFromString("isForeground")),
              scene.responds(to: update)
        else { return }
        let pause = view.isHidden && !isPiP(c)
        guard pause || paused.contains(entry.uuid),
              settings.value(forKey: "foreground") as? Bool == pause
        else { return }
        let block: @convention(block) (NSObject) -> Void = {
            // LCABLog.add("foreground block pause=\(pause ? 1 : 0)")
            if $0.responds(
                to: NSSelectorFromString("setForeground:")) {
                $0.setValue(!pause, forKey: "foreground")
            }
        }
        // Write the scene directly: appSceneVC's
        // updateSettingsWithBlock only keeps the frame on
        // the hostingController path, dropping foreground.
        _ = scene.perform(update, with: block)
        // Self.lastZAction = (pause ? "fgpause " : "fgresume ")
        //     + entry.name + " " + Self.timeStamp()
        if pause { paused.insert(entry.uuid) }
        else { paused.remove(entry.uuid) }
    }

    static func prunePaused(liveUUIDs: Set<String>) {
        paused.formIntersection(liveUUIDs)
    }

    private static func stopPiPIfNeeded(_ view: UIView) {
        let delegate = NSSelectorFromString("_viewDelegate")
        let check = NSSelectorFromString("isPiPWithDecoratedVC:")
        let stop = NSSelectorFromString("stopPiP")
        guard view.responds(to: delegate),
              let vc = view.perform(delegate)?
                .takeUnretainedValue() as? NSObject,
              let cls = NSClassFromString("PiPManager") as AnyObject?,
              cls.responds(to: NSSelectorFromString("shared")),
              let pip = cls.perform(NSSelectorFromString("shared"))?
                .takeUnretainedValue() as? NSObject,
              pip.responds(to: check), pip.responds(to: stop)
        else { return }
        typealias Fn = @convention(c) (AnyObject, Selector, AnyObject) -> Bool
        let isPiP = unsafeBitCast(pip.method(for: check), to: Fn.self)
        if isPiP(pip, check, vc) {
            _ = pip.perform(stop)
        }
    }

    private func switchTo(_ entry: RunningAppEntry,
                          hero: Bool = false) {
        Self.pinnedFrontUUID = nil
        Self.lastCardSwitchUUID = entry.uuid
        Self.lastCardSwitchAt = Date()
        Self.barRetry[entry.uuid] = nil
        guard let view = entry.view else {
            RunningApps.shared.unregister(uuid: entry.uuid)
            rebuildCards()
            return
        }
        RunningApps.shared.promote(uuid: entry.uuid)
        view.layer.removeAllAnimations()
        Self.stopPiPIfNeeded(view)
        view.isHidden = false
        view.alpha = 1
        view.transform = .identity
        // Keep floating windows on top throughout: insert a
        // full-screen target below them instead of bringing
        // it to front and re-raising them (visible jump).
        if Self.isMaximized(view),
           let superview = view.superview {
            let floating = RunningApps.shared.liveEntries()
                .compactMap { $0.view }
                .filter {
                    $0 !== view && !$0.isHidden
                        && !Self.isMaximized($0)
                        && $0.superview === superview
                }
            UIView.performWithoutAnimation {
                if let lowest = floating.min(by: {
                    superview.subviews.firstIndex(of: $0) ?? 0
                        < superview.subviews.firstIndex(of: $1) ?? 0
                }) {
                    superview.insertSubview(
                        view, belowSubview: lowest)
                } else {
                    superview.bringSubviewToFront(view)
                }
            }
        } else {
            view.superview?.bringSubviewToFront(view)
            Self.raiseFloatingWindows()
        }
        if let manager {
            EdgeDockAutoCollapse.collapse(manager)
        }
        // Hero: grow the tapped card to full screen while
        // the switcher background fades, instead of a plain
        // cross-fade. Skipped for windowed targets (they do
        // not fill the screen) and Reduce Motion.
        if hero, isOpen, Self.isMaximized(view),
           !UIAccessibility.isReduceMotionEnabled,
           let root = rootViewController?.view,
           let card = cards.first(where: {
               $0.entryUUID == entry.uuid
           }),
           let canvas = cardCanvas,
           card.hasLivePreview, let expanded = card.expandedTransform(in: root) {
            // Keep the portal, mask and card in the same coordinate system.
            // Freeze scroll effects so deceleration cannot overwrite the zoom.
            inputWindow?.rootViewController?.view.isUserInteractionEnabled = false
            scrollView?.delegate = nil
            card.layer.zPosition = 101
            card.prepareForExpansion()
            UIView.animate(
                withDuration: 0.38, delay: 0,
                usingSpringWithDamping: 1,
                initialSpringVelocity: 0,
                options: .beginFromCurrentState,
                animations: {
                    card.transform = expanded
                    card.innerView.layer.cornerRadius = 0
                    self.inputWindow?.rootViewController?.view.alpha = 0
                    for sub in root.subviews where sub !== canvas {
                        sub.alpha = 0
                    }
                    for other in self.cards where other !== card {
                        other.alpha = 0
                    }
                }, completion: { _ in
                    guard self.cardCanvas === canvas else { return }
                    Self.raiseFloatingWindows()
                    self.dismiss(animated: false)
                })
            UIView.animate(
                withDuration: 0.16, delay: 0.2,
                options: .beginFromCurrentState) {
                canvas.alpha = 0
            }
            return
        }
        dismiss()
    }

    private func close(_ entry: RunningAppEntry) {
        terminate(entry)
        RunningApps.shared.unregister(uuid: entry.uuid)
        if RunningApps.shared.liveEntries().isEmpty {
            dismiss()
        } else {
            rebuildCards()
        }
    }

    /// Terminate the guest via its window controller's official
    /// close path (same as the window bar's ✕ button). The exit
    /// hook skips the upstream CurlUp for manual closes.
    private func terminate(_ entry: RunningAppEntry) {
        Self.paused.remove(entry.uuid)
        Self.locked.remove(entry.uuid)
        guard let view = entry.view else { return }
        if let controller = Self.controller(of: view) {
            let closeSelector = NSSelectorFromString("closeWindow")
            if controller.responds(to: closeSelector) {
                view.isHidden = true
                _ = controller.perform(closeSelector)
                return
            }
        }
        if let manager {
            let selector = NSSelectorFromString("removeRunningApp:")
            if manager.responds(to: selector) {
                _ = manager.perform(selector, with: entry.uuid)
            }
        }
        view.removeFromSuperview()
    }

    @objc private func clearAllTapped() {
        let entries = RunningApps.shared.liveEntries()
            .filter { !Self.locked.contains($0.uuid) }
        guard !entries.isEmpty else { return }
        let alert = UIAlertController(
            title: L10n.clearAllTitle,
            message: L10n.clearAllMessage(count: entries.count),
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(
            title: L10n.cancel, style: .cancel))
        alert.addAction(UIAlertAction(
            title: L10n.closeAll, style: .destructive) { [weak self] _ in
            guard let self else { return }
            let targets = cards.filter {
                !Self.locked.contains($0.entryUUID)
            }
            for card in targets {
                card.animateUpAndOut()
            }
            let total = 0.3 + Double(max(targets.count - 1, 0)) * 0.05
            DispatchQueue.main.asyncAfter(deadline: .now() + total) {
                for entry in entries {
                    self.terminate(entry)
                    RunningApps.shared.unregister(uuid: entry.uuid)
                }
                if RunningApps.shared.liveEntries().isEmpty {
                    self.dismiss(animated: false)
                } else {
                    self.rebuildCards()
                }
            }
        })
        inputWindow?.rootViewController?.present(alert, animated: true)
    }
}

// Even when controls fade out or are disabled during the exit animation,
// an in-bounds touch belongs to the switcher until this window is hidden.
private final class SwitcherInputWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if let hit = super.hitTest(point, with: event) { return hit }
        guard !isHidden, bounds.contains(point) else { return nil }
        return self
    }
}

// A swipe starting over the clear button should scroll, while a tap
// still belongs exclusively to the button.
private final class SwitcherScrollView: UIScrollView {
    override func touchesShouldCancel(in view: UIView) -> Bool { true }
}

private final class SwitcherViewController: UIViewController {
    var onLayout: ((CGRect) -> Void)?

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        onLayout?(view.bounds)
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        .all
    }
}

// MARK: - Card

final class SwitcherCardView: UIView {
    var onTap: (() -> Void)?
    var onHold: (() -> Void)?
    var onClose: (() -> Void)?
    var onPanEnded: (() -> Void)?
    var onLock: (() -> Void)?
    var entryUUID: String { entry.uuid }
    var isLocked = false {
        didSet {
            lockIcon.isHidden = !isLocked
            if isLocked, !oldValue {
                lockIcon.transform = CGAffineTransform(
                    scaleX: 0.4, y: 0.4)
                UIView.animate(
                    withDuration: 0.35, delay: 0,
                    usingSpringWithDamping: 0.5,
                    initialSpringVelocity: 0) {
                    self.lockIcon.transform = .identity
                }
            }
        }
    }
    private let lockIcon = UIImageView(
        image: UIImage(systemName: "lock.fill"))
    let innerView = UIView()

    private let entry: RunningAppEntry
    private var portal: CALayer?
    var hasLivePreview: Bool { portal != nil }
    private let iconView = UIImageView()
    private let nameLabel = UILabel()
    private let gradientLayer = CAGradientLayer()

    init(entry: RunningAppEntry) {
        self.entry = entry
        super.init(frame: .zero)
        innerView.layer.cornerRadius = 28
        innerView.layer.masksToBounds = true
        innerView.backgroundColor = UIColor(white: 0.14, alpha: 1)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.45
        layer.shadowRadius = 24
        layer.shadowOffset = CGSize(width: 0, height: 10)
        innerView.layer.borderWidth = 0.5
        innerView.layer.borderColor = UIColor.white
            .withAlphaComponent(0.18).cgColor
        innerView.isUserInteractionEnabled = false
        addSubview(innerView)
        lockIcon.tintColor = .white
        lockIcon.layer.shadowColor = UIColor.black.cgColor
        lockIcon.layer.shadowOpacity = 0.55
        lockIcon.layer.shadowRadius = 4
        lockIcon.layer.shadowOffset = .zero
        lockIcon.contentMode = .center
        lockIcon.isHidden = true
        addSubview(lockIcon)

        gradientLayer.colors = [
            UIColor(white: 0.22, alpha: 1).cgColor,
            UIColor(white: 0.08, alpha: 1).cgColor,
        ]
        innerView.layer.addSublayer(gradientLayer)

        iconView.contentMode = .scaleAspectFit
        iconView.layer.cornerRadius = 22
        iconView.layer.masksToBounds = true
        innerView.addSubview(iconView)

        nameLabel.text = entry.name
        nameLabel.textColor = .white
        nameLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        nameLabel.textAlignment = .center
        innerView.addSubview(nameLabel)

        if let controller = CardSwitcher.controller(of: entry.view),
           controller.responds(to: NSSelectorFromString("appSceneVC")),
           let scene = controller.value(forKey: "appSceneVC") as? UIViewController,
           let source = scene.viewIfLoaded, source.window != nil,
           !source.isHidden, source.alpha > 0, !source.bounds.isEmpty,
           let mirror = LCABScenePortal(source.layer) {
            portal = mirror
            mirror.bounds = source.bounds
            innerView.layer.addSublayer(mirror)
            iconView.isHidden = true
            nameLabel.isHidden = true
        } else {
            iconView.image = AppIconLoader.icon(appName: entry.name)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // Use the same geometry in both directions, including for side cards
    // whose parent has a nonzero bounds origin after horizontal scrolling.
    func expandedTransform(in root: UIView) -> CGAffineTransform? {
        guard let parent = superview, !bounds.isEmpty, !root.bounds.isEmpty else {
            return nil
        }
        let screen = parent.convert(root.bounds, from: root)
        let scale = screen.width / bounds.width
        return CGAffineTransform(
            translationX: screen.midX - center.x,
            y: screen.midY - center.y
        ).scaledBy(x: scale, y: scale)
    }

    func prepareForExpansion() {
        lockIcon.isHidden = true
        layer.shadowOpacity = 0
        innerView.layer.borderWidth = 0
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        innerView.frame = bounds
        gradientLayer.frame = bounds
        if let portal {
            let scale = min(bounds.width / portal.bounds.width,
                            bounds.height / portal.bounds.height)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            portal.position = CGPoint(x: bounds.midX, y: bounds.midY)
            portal.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            CATransaction.commit()
        }
        let iconSize: CGFloat = 96
        iconView.frame = CGRect(
            x: (bounds.width - iconSize) / 2,
            y: bounds.height / 2 - iconSize / 2 - 24,
            width: iconSize, height: iconSize)
        nameLabel.frame = CGRect(
            x: 16, y: iconView.frame.maxY + 16,
            width: bounds.width - 32, height: 24)
        lockIcon.frame = CGRect(
            x: bounds.width - 40, y: 12, width: 28, height: 28)
    }

    // Preserve the horizontal position if a vertical drag interrupts paging.
    private var panBase = CGAffineTransform.identity

    func cardPanned(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: gesture.view?.window)
        switch gesture.state {
        case .began:
            panBase = transform
        case .changed:
            // Pull-down gets rubber-band resistance instead
            // of a hard 40pt stop.
            let dy = translation.y < 0 ? translation.y
                : 40 * (1 - 1 / (translation.y / 80 + 1))
            var dragged = panBase
            dragged.ty += dy
            transform = dragged
            alpha = max(0.35, 1 + dy / 320)
        case .ended, .cancelled:
            let velocity = gesture.velocity(in: gesture.view?.window).y
            if gesture.state == .ended, translation.y > 90 {
                UIImpactFeedbackGenerator(style: .rigid)
                    .impactOccurred()
                // Toggle after the spring-back finishes so the
                // rebuild does not cut the animation.
                let lock = onLock
                let ended = onPanEnded
                onPanEnded = { [weak self] in
                    self?.onPanEnded = ended
                    ended?(); lock?()
                }
            }
            if gesture.state == .ended && (translation.y < -110 || velocity < -700) {
                animateOutAndClose()
            } else {
                // Spring back carrying the release velocity
                // (signed, normalized by remaining distance).
                let distance = -transform.ty
                let initial = abs(distance) > 1
                    ? max(-10, min(velocity / distance, 10)) : 0
                UIView.animate(
                    withDuration: 0.3, delay: 0,
                    usingSpringWithDamping: 0.85,
                    initialSpringVelocity: initial,
                    options: .allowUserInteraction) {
                    self.transform = self.panBase
                    self.alpha = 1
                } completion: { _ in
                    self.onPanEnded?()
                }
            }
        default:
            break
        }
    }

    /// Straight up and gone, iOS-switcher style: no flip, a
    /// slight shrink as it leaves. Shared by swipe-up close,
    /// the ✕ button and clear-all.
    func animateUpAndOut() {
        let scale = transform.a * 0.92
        transform = CGAffineTransform(
            a: scale, b: 0, c: 0, d: scale,
            tx: transform.tx, ty: -bounds.height)
        alpha = 0
    }

    private func animateOutAndClose() {
        UIView.animate(withDuration: 0.25, animations: {
            self.animateUpAndOut()
        }, completion: { _ in
            self.onClose?()
        })
    }


}


/// Watches decorated controllers' isMaximized so a window
/// bar appears the moment an app shrinks to a window.
final class MaximizedObserver: NSObject {
    static let shared = MaximizedObserver()

    override func observeValue(
        forKeyPath keyPath: String?, of object: Any?,
        change: [NSKeyValueChangeKey: Any]?,
        context: UnsafeMutableRawPointer?) {
        guard keyPath == "isMaximized",
              let controller = object as? NSObject,
              (change?[.newKey] as? Bool) == false
        else { return }
        DispatchQueue.main.async {
            guard let entry = RunningApps.shared.liveEntries()
                .first(where: {
                    CardSwitcher.controller(of: $0.view)
                        === controller
                }) else { return }
            _ = controller.perform(NSSelectorFromString(
                "updateVerticalConstraints"))
            CardSwitcher.styleBarNow(entry)
            // CardSwitcher.lastZAction =
            //     "bar-now " + entry.name + " "
            //     + CardSwitcher.timeStamp()
        }
    }
}
