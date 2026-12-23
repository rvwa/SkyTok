// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import Foundation

/// 1.4.3: points an app at the App Group of the signing profile. Every Info.plist of the app and its extensions is read;
/// a top-level string that names an App Group («group.…») the profile does not have becomes the profile's first group
/// (one the profile has stays). Plists keep their format (binary or XML).
enum AppGroupFix {
    static func apply(in folder: URL, groups: [String]) {
        guard let first = groups.first else { return }
        let fm = FileManager.default
        guard let walker = fm.enumerator(at: folder.appendingPathComponent("Payload"), includingPropertiesForKeys: nil) else { return }
        for case let url as URL in walker where url.lastPathComponent == "Info.plist" {
            let dir = url.deletingLastPathComponent().pathExtension
            guard dir == "app" || dir == "appex" else { continue }
            guard let data = try? Data(contentsOf: url) else { continue }
            var format = PropertyListSerialization.PropertyListFormat.binary
            guard var dict = (try? PropertyListSerialization.propertyList(from: data, options: [], format: &format)) as? [String: Any] else { continue }
            var changed = false
            for (k, v) in dict {
                guard let s = v as? String, s.hasPrefix("group."), !groups.contains(s) else { continue }
                dict[k] = first
                changed = true
                BuildLog.add("app group: \(url.deletingLastPathComponent().lastPathComponent) \(k) \(s) -> \(first)")
            }
            if changed, let out = try? PropertyListSerialization.data(fromPropertyList: dict, format: format, options: 0) {
                try? out.write(to: url, options: .atomic)
            }
        }
    }
}
