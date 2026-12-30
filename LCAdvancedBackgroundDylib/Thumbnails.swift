import ObjectiveC
import UIKit

enum LCSharedPaths {
    static func directory() -> URL? {
        // Guest: derive from our own container path, which is
        // .../LiveContainer/Data/Application/<uuid> (or
        // .../Containers/<uuid> under the same LiveContainer
        // folder). This avoids app-group resolution differences
        // between host and guest processes.
        let env = ProcessInfo.processInfo.environment
        for key in ["LP_HOME_PATH", "HOME"] {
            guard let value = env[key] else { continue }
            let components = value.split(separator: "/").map(String.init)
            if let index = components.lastIndex(of: "LiveContainer") {
                let base = "/" + components[...index].joined(separator: "/")
                return URL(fileURLWithPath: base).appendingPathComponent(
                    "LCAdvancedBackground", isDirectory: true)
            }
        }
        guard let group = appGroupPath() else { return nil }
        return group.appendingPathComponent(
            "LiveContainer/LCAdvancedBackground", isDirectory: true)
    }


    /// Real app-group container, asked from LiveContainer itself
    /// when possible (its guest hook redirects hardcoded group IDs
    /// to an empty folder).
    static func appGroupPath() -> URL? {
        for (className, selectorName) in [("LCSharedUtils", "appGroupPath"),
                                          ("NSUserDefaults", "lcAppGroupPath")] {
            guard let cls = NSClassFromString(className) else { continue }
            let selector = NSSelectorFromString(selectorName)
            guard let method = class_getClassMethod(cls, selector)
            else { continue }
            typealias IMP = @convention(c) (AnyClass, Selector)
                -> Unmanaged<AnyObject>?
            let imp = unsafeBitCast(
                method_getImplementation(method), to: IMP.self)
            guard let object = imp(cls, selector)?.takeUnretainedValue()
            else { continue }
            if let url = object as? URL { return url }
            if let path = object as? String, !path.isEmpty {
                return URL(fileURLWithPath: path, isDirectory: true)
            }
        }
        return FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier:
                "group.com.kdt.livecontainer")
    }
}

// MARK: - App icons (fallback card face)

enum AppIconLoader {
    private static var cache: [String: UIImage?] = [:]

    static func icon(appName: String) -> UIImage? {
        if let hit = cache[appName] { return hit }
        for directory in applicationsDirectories() {
            guard let bundles = try? FileManager.default
                .contentsOfDirectory(at: directory,
                                     includingPropertiesForKeys: nil)
            else { continue }
            for bundle in bundles
            where bundle.pathExtension.lowercased() == "app" {
                guard matches(bundle: bundle, appName: appName),
                      let icon = icon(inBundle: bundle) else { continue }
                cache[appName] = icon
                return icon
            }
        }
        // Cache failures too: syncWindowBar retries every tick,
        // and rescanning all bundles each time is wasted work.
        cache.updateValue(nil, forKey: appName)
        return nil
    }

    private static func applicationsDirectories() -> [URL] {
        var directories: [URL] = []
        if let home = ProcessInfo.processInfo.environment["HOME"] {
            directories.append(URL(fileURLWithPath: home)
                .appendingPathComponent("Documents/Applications"))
        }
        if let group = LCSharedPaths.appGroupPath() {
            directories.append(group.appendingPathComponent(
                "LiveContainer/Applications"))
            directories.append(group.appendingPathComponent(
                "LiveContainer/Shared/Applications"))
        }
        return directories
    }

    private static func matches(bundle: URL, appName: String) -> Bool {
        if bundle.deletingPathExtension().lastPathComponent == appName {
            return true
        }
        guard let info = plist(at: bundle
            .appendingPathComponent("Info.plist")) else { return false }
        let names = [info["CFBundleDisplayName"] as? String,
                     info["CFBundleName"] as? String]
        return names.contains(appName)
    }

    private static func icon(inBundle bundle: URL) -> UIImage? {
        var candidates: [String] = []
        if let info = plist(at: bundle
            .appendingPathComponent("Info.plist")),
           let icons = info["CFBundleIcons"] as? [String: Any],
           let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
           let files = primary["CFBundleIconFiles"] as? [String] {
            for file in files {
                candidates += ["\(file)@3x.png", "\(file)@2x.png",
                               "\(file).png"]
            }
        }
        candidates += ["AppIcon60x60@3x.png", "AppIcon60x60@2x.png"]
        for candidate in candidates {
            let url = bundle.appendingPathComponent(candidate)
            if let image = UIImage(contentsOfFile: url.path) {
                return image
            }
        }
        return nil
    }

    private static func plist(at url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url),
              let object = try? PropertyListSerialization.propertyList(
                from: data, options: [], format: nil)
        else { return nil }
        return object as? [String: Any]
    }
}

// MARK: - Liquid glass helper
