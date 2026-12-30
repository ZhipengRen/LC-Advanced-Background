import UIKit

private struct GuestSnapshot: Decodable {
    let name, bundle, preferred, active, language: String
    let enabled: Bool
    let audio, pip, canRequest: Bool
    let location: Int
    let codes, names: [String]
}

private struct DiagnosticReport: Decodable {
    let sections: [[[String: String]]]
    let titles: [String]
    let strings: [String: String]
    let report: String
    let rtl: Bool

    func apply(to controller: IMDiagnosticsSheetViewController) {
        controller.sections = sections
        controller.sectionTitles = titles
        controller.strings = strings
        controller.reportText = report
        controller.rightToLeft = rtl
        if controller.isViewLoaded { controller.reloadReport() }
    }
}

// Darwin notifications carry no data. Only answer fresh requests for this
// guest, with a distinct reply file per request so stale logs never reappear.
enum GuestDiagnostics {
    private static var token: Int32 = 0
    private static var prefix: String { "com.john.lcadvancedbackground.diagnostics." }
    private struct Request: Codable {
        let id: UUID
        let date: Date
        let action: String
    }

    private static func base(_ uuid: String) -> URL? {
        guard !uuid.isEmpty, !uuid.contains("/"), uuid != ".", uuid != ".." else { return nil }
        return KeepAliveControls.store?.directory.appendingPathComponent("diagnostics")
            .appendingPathComponent(uuid.uppercased())
    }

    static func listen(uuid: String) {
        guard let file = base(uuid) else { return }
        notify_register_dispatch(prefix + uuid.uppercased(), &token, .main) { _ in
            guard let data = try? Data(contentsOf: file),
                  let request = try? JSONDecoder().decode(Request.self, from: data),
                  abs(request.date.timeIntervalSinceNow) < 3 else { return }
            try? FileManager.default.removeItem(at: file)
            let reply = file.appendingPathExtension(request.id.uuidString)
            let snapshot = LCDiagnosticSnapshot(request.action)
            try? snapshot.write(to: reply, options: .atomic)
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                try? FileManager.default.removeItem(at: reply)
            }
        }
    }

    fileprivate static func send<Response: Decodable>(_ action: String, to uuid: String, completion: @escaping (Response?) -> Void) {
        guard let file = base(uuid) else { completion(nil); return }
        let request = Request(id: UUID(), date: Date(), action: action)
        let reply = file.appendingPathExtension(request.id.uuidString)
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try JSONEncoder().encode(request).write(to: file, options: .atomic)
        } catch { completion(nil); return }
        notify_post(prefix + uuid.uppercased())
        func read(_ remaining: Int) {
            if let data = try? Data(contentsOf: reply) {
                try? FileManager.default.removeItem(at: reply)
                completion(try? JSONDecoder().decode(Response.self, from: data))
            } else if remaining > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { read(remaining - 1) }
            } else {
                if let data = try? Data(contentsOf: file),
                   (try? JSONDecoder().decode(Request.self, from: data))?.id == request.id {
                    try? FileManager.default.removeItem(at: file)
                }
                completion(nil)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { read(20) }
    }
}

final class InlineDiagnostics: UIStackView {
    private let uuid: String
    private let zh = L10n.isChinese
    private var generation = 0
    private var busy = false
    private var pendingRefresh = false
    private weak var detail: IMDiagnosticsSheetViewController?

    init(entry: RunningAppEntry) {
        uuid = entry.uuid
        super.init(frame: .zero)
        axis = .vertical
        spacing = 12
        addArrangedSubview(SheetUI.card(SheetUI.label(entry.name + (zh ? " · 正在读取…" : " · Loading…"),
                                                    IMTheme.bodyFont(), secondary: true)))
        request("read")
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func refresh() {
        if busy { pendingRefresh = true }
        else { request("read") }
    }

    private func request(_ action: String, retries: Int = 15, awaitingLocation: Bool = false) {
        guard !busy else { return }
        busy = true
        generation += 1
        let version = generation
        isUserInteractionEnabled = false
        GuestDiagnostics.send(action, to: uuid) { [weak self] (snapshot: GuestSnapshot?) in
            guard let self else { return }
            self.busy = false
            self.isUserInteractionEnabled = true
            self.arrangedSubviews.forEach { $0.removeFromSuperview() }
            guard let snapshot else {
                let message = self.zh ? "应用未响应，请将应用置于前台后重试。" :
                    "No response. Bring the app to the front and retry."
                self.addArrangedSubview(SheetUI.card(SheetUI.column([
                    SheetUI.label(message, IMTheme.bodyFont()),
                    self.command(self.zh ? "重试" : "Retry", "read")])))
                return
            }
            self.display(snapshot)
            if self.pendingRefresh {
                self.pendingRefresh = false
                self.refresh()
                return
            }
            let waiting = (awaitingLocation || action == "location") && snapshot.location == 0
            if retries > 0 && waiting {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                    guard let self, self.generation == version, self.window != nil else { return }
                    self.request("read", retries: retries - 1, awaitingLocation: waiting)
                }
            }
        }
    }

    private func showDiagnostics(_ action: String) {
        // Pushing the report detaches the settings view from its window. Use
        // the visible report's navigation controller for checks and clearing.
        let navigation = detail?.navigationController ??
            (window?.rootViewController?.presentedViewController as? UINavigationController)
        guard !busy, let nav = navigation else { return }
        busy = true
        generation += 1
        GuestDiagnostics.send(action, to: uuid) { [weak self, weak nav] (report: DiagnosticReport?) in
            guard let self else { return }
            self.busy = false
            guard let nav, nav.viewIfLoaded?.window != nil else { return }
            guard action == "details" || nav.topViewController === self.detail else { return }
            guard let report, report.sections.count == report.titles.count else {
                let error = UIAlertController(title: self.zh ? "应用未响应" : "App unavailable",
                                              message: nil, preferredStyle: .alert)
                error.addAction(UIAlertAction(title: self.zh ? "好" : "OK", style: .default))
                nav.present(error, animated: true)
                return
            }
            if action == "details" {
                let viewer = IMDiagnosticsSheetViewController(style: .insetGrouped)
                viewer.requestAction = { [weak self] command in self?.showDiagnostics(command) }
                report.apply(to: viewer)
                self.detail = viewer
                nav.pushViewController(viewer, animated: true)
            } else if let viewer = self.detail {
                report.apply(to: viewer)
            }
        }
    }

    private func command(_ title: String, _ action: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.contentHorizontalAlignment = .leading
        button.addAction(UIAction { [weak self] _ in self?.request(action) }, for: .touchUpInside)
        return button
    }

    private func display(_ snapshot: GuestSnapshot) {
        let name = SheetUI.label(snapshot.name, IMTheme.titleFont())
        let bundle = SheetUI.label(snapshot.bundle, IMTheme.captionFont(), secondary: true)
        let badge = SheetUI.label(snapshot.enabled ? (zh ? "保活已开启" : "Enabled") : (zh ? "未开启" : "Off"),
                                  IMTheme.captionFont(), secondary: true)
        if snapshot.enabled { badge.textColor = IMTheme.accent() }
        let heading = SheetUI.row(SheetUI.column([name, bundle]), badge)
        addArrangedSubview(SheetUI.card(heading))
        let body = SheetUI.column([], spacing: 10)
        addArrangedSubview(SheetUI.card(body))
        func line(_ title: String, _ value: String) {
            let detail = SheetUI.label(value, IMTheme.bodyFont(), secondary: true)
            detail.textAlignment = .right
            body.addArrangedSubview(SheetUI.row(SheetUI.label(title, IMTheme.bodyFont()), detail))
        }
        let statuses = zh ? ["未请求", "受限", "已拒绝", "始终允许", "使用期间允许"] :
            ["Not requested", "Restricted", "Denied", "Always", "While in use"]
        line(zh ? "首选模式" : "Preferred mode", snapshot.preferred)
        line(zh ? "运行模式" : "Active mode", snapshot.active)
        line(zh ? "后台音频" : "Background audio", snapshot.audio ? (zh ? "已声明" : "Declared") : (zh ? "缺失" : "Missing"))
        if !snapshot.audio {
            let warning = SheetUI.label(zh ? "应用未声明后台音频。签名前需在 Info.plist 的 UIBackgroundModes 中加入 audio。" :
                "Add audio to UIBackgroundModes in Info.plist before signing for background audio.",
                IMTheme.captionFont())
            warning.textColor = IMTheme.warning()
            body.addArrangedSubview(warning)
        }
        line(zh ? "定位权限" : "Location", statuses.indices.contains(snapshot.location) ?
             statuses[snapshot.location] : (zh ? "未声明" : "Not declared"))
        if snapshot.canRequest && snapshot.location == 0 {
            body.addArrangedSubview(command(zh ? "请求定位权限" : "Request location access", "location"))
        }
        if snapshot.pip { body.addArrangedSubview(command(zh ? "关闭画中画" : "Close PiP", "closePiP")) }
        body.addArrangedSubview(command(zh ? "刷新状态" : "Refresh status", "read"))

        let preferences = SheetUI.column([], spacing: 10)
        addArrangedSubview(SheetUI.card(preferences))
        let language = UIButton(type: .system)
        language.showsMenuAsPrimaryAction = true
        language.menu = UIMenu(children: zip(snapshot.codes, snapshot.names).map { code, name in
            if code == snapshot.language { language.setTitle(name, for: .normal) }
            return UIAction(title: name, state: code == snapshot.language ? .on : .off) { [weak self] _ in
                self?.request("language." + code)
            }
        })
        preferences.addArrangedSubview(SheetUI.row(SheetUI.label(zh ? "诊断语言" : "Language", IMTheme.bodyFont()), language))
        let title = zh ? "诊断" : "Diagnostics"
        let info = zh ? "检查钩子、音频和最近的日志。" : "Inspect hooks, audio, and the recent log."
        let text = SheetUI.column([SheetUI.label(title, IMTheme.headlineFont()),
                                   SheetUI.label(info, IMTheme.captionFont(), secondary: true)])
        let arrow = UIImageView(image: UIImage(systemName: "chevron.forward"))
        arrow.tintColor = .tertiaryLabel
        let button = SheetUI.button(SheetUI.row(text, arrow), title: title) { [weak self] in
            self?.showDiagnostics("details")
        }
        button.accessibilityHint = info
        addArrangedSubview(SheetUI.card(button))
    }
}
