// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import Foundation

/// Where Skytok builds are published: the owner's own Cloudflare Worker (server/releases-worker), since both
/// GitHub accounts were suspended. `releases.json` uses the GitHub release JSON shape, so any GitHub
/// `…/releases` API URL also works as a feed (override via UserDefaults "source.feed").
enum ReleaseSource {
    static let defaultBase = "https://skytok.site"   // 1.0.12: own server (Cloudflare KV hit its daily limit)

    static var base: String {
        // 1.4.8: a base saved with a trailing «/» made «//beta/…», which the server refuses (400)
        (UserDefaults.standard.string(forKey: "source.base").flatMap { $0.hasPrefix("https://") && !$0.contains(".workers.dev") ? $0 : nil } ?? defaultBase)
            .replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
    }

    static var slug: String { URL(string: base)?.host ?? base }

    static var feedURL: URL { URL(string: "\(base)/releases.json")! }

    /// Static itms-services manifest (patcher/release/repo/install/manifest.plist). iOS only accepts a
    /// manifest over trusted HTTPS; the IPA it points to is served by LocalServer on 127.0.0.1.
    static func manifestURL(bundleID: String, title: String, version: String, port: UInt16, token: String) -> URL {
        var c = URLComponents(string: "\(base)/install/manifest.plist")!
        c.queryItems = [URLQueryItem(name: "bundle", value: bundleID),
                        URLQueryItem(name: "title", value: title),
                        URLQueryItem(name: "version", value: version),
                        URLQueryItem(name: "port", value: String(port)),
                        URLQueryItem(name: "t", value: token)]
        return c.url!
    }
}

struct GHAsset: Decodable, Hashable {
    let id: Int
    let name: String
    let size: Int64
    let browserDownloadUrl: URL
    /// "sha256:<hex>", filled by GitHub for assets uploaded since mid-2025.
    let digest: String?
}

struct GHRelease: Decodable, Identifiable, Hashable {
    let id: Int
    let tagName: String
    let name: String?
    let body: String?
    let draft: Bool
    let prerelease: Bool
    let publishedAt: Date?
    let htmlUrl: URL
    let assets: [GHAsset]
    /// Beta feed only: already moved into the public feed.
    let promoted: Bool?
    /// 1.4.27 (owner 22.12, «бета создателя»): "creator" — a new build only the owner sees, not yet in the testers' beta.
    let channel: String?
    var inCreatorBeta: Bool { channel == "creator" }
    /// 1.2.0: set when the owner gave the release its public version and name while moving a beta into the public
    /// feed («2.3.0» + «Epic Style Update»). tag_name is then v<displayVersion>; the patcher writes both into the
    /// IPA's Info.plist (SkyTokDisplayVersion / SkyTokUpdateName), the mod shows them and is switched off by
    /// displayVersion. modVersion = the version compiled into the dylib (for reference).
    let displayVersion: String?
    let updateName: String?
    let modVersion: String?
    /// 1.2.5: CLD_BUILD of the mod package ("mod_build"): updates are compared by it, not by the shown number.
    let modBuild: Int?
    /// 1.2.0: the changelog in other languages {"en": …, "uk": …, "be": …}; `body` stays Russian.
    let notesI18n: [String: String]?

    /// The mod package (dylib + ElleKit + resources) the patcher injects into the user's TikTok.
    var modPackage: GHAsset? {
        assets.first { $0.name.lowercased().hasPrefix("skytok-mod") && $0.name.lowercased().hasSuffix(".zip") }
    }

    /// 1.4.29: the tweak as a .deb for a jailbreak (skytok-mod-<ver>.deb), when the release carries one. The name becomes
    /// the saved file's name, so it must be one plain path segment.
    var debPackage: GHAsset? {
        assets.first { $0.name.range(of: "^skytok-mod-[0-9A-Za-z._-]{1,40}\\.deb$", options: .regularExpression) != nil }
    }

    /// The TikTok IPA this mod is built for, when the owner has put it on the server (TikTok-<ver>.ipa):
    /// the patcher downloads it itself, so the user doesn't have to find a decrypted file.
    var tiktokIPA: GHAsset? {
        assets.first { $0.name.lowercased().hasPrefix("tiktok-") && $0.name.lowercased().hasSuffix(".ipa") }
    }

    /// A newer build of this app, if the release carries one.
    var patcherIPA: GHAsset? {
        // 1.4.0: SkyStore-*.ipa; the same file also goes out as SkytokPatcher-*.ipa for the banner of older builds.
        assets.first { $0.name.lowercased().hasPrefix("skystore-") && $0.name.lowercased().hasSuffix(".ipa") }
            ?? assets.first { $0.name.lowercased().hasPrefix("skytokpatcher") && $0.name.lowercased().hasSuffix(".ipa") }
    }

    var version: String { tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName }

    /// "0.35.0" for both v0.35.0 and a same-version re-release tagged v0.35.0-202611031200.
    var baseVersion: String { version.split(separator: "-").first.map(String.init) ?? version }

    var title: String {
        if let name, !name.isEmpty { return name }
        return "Skytok \(version)"
    }

    /// Lines like `sha256 skytok-mod-0.1.0.zip: <hex>` or `patcher: 1.0.0` written by prepare-release.sh.
    private func field(_ key: String) -> String? {
        guard let body else { return nil }
        for raw in body.split(whereSeparator: \.isNewline) {
            let line = raw.replacingOccurrences(of: "`", with: "").trimmingCharacters(in: .whitespaces)
            guard line.lowercased().hasPrefix(key.lowercased()) else { continue }
            return line.dropFirst(key.count).trimmingCharacters(in: CharacterSet(charactersIn: ": ").union(.whitespaces))
        }
        return nil
    }

    /// 1.4.21 (review P1): the tag names a folder of the mod cache, so it must be one plain path segment.
    var safeTag: String? {
        let ok = tagName.count <= 64 && tagName.range(of: "^[A-Za-z0-9][A-Za-z0-9._-]*$", options: .regularExpression) != nil
        return ok && !tagName.contains("..") ? tagName : nil
    }

    /// SHA-256 of an asset: GitHub's own digest, else the `sha256 <name>:` line in the notes.
    func expectedSHA256(of asset: GHAsset) -> String? {
        if let d = asset.digest, d.hasPrefix("sha256:") { return String(d.dropFirst(7)).lowercased() }
        guard let hex = field("sha256 \(asset.name)")?.lowercased(), hex.count == 64, hex.allSatisfy(\.isHexDigit)
        else { return nil }
        return hex
    }

    var patcherVersion: String? { field("patcher") }
    var tiktokVersion: String? { field("tiktok") }

    /// What the mod reports as its version (key of /versions/status.json): the public version from Info.plist when
    /// the release has one, else the version compiled in (= the tag).
    var statusVersion: String { displayVersion.flatMap { $0.isEmpty ? nil : $0 } ?? baseVersion }

    /// The changelog in the patcher's language when the server has it (be/uk fall back to English), else Russian.
    var localizedNotes: String {
        let lang = L10n.language
        guard lang != .ru, let t = notesI18n else { return notes }
        let pick = t[lang.rawValue].flatMap { $0.isEmpty ? nil : $0 } ?? t["en"].flatMap { $0.isEmpty ? nil : $0 }
        return pick?.trimmingCharacters(in: .whitespacesAndNewlines) ?? notes
    }

    /// Release notes without the machine-readable lines.
    var notes: String {
        (body ?? "")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter {
                let l = $0.lowercased().replacingOccurrences(of: "`", with: "").trimmingCharacters(in: .whitespaces)
                return !(l.hasPrefix("sha256 ") || l.hasPrefix("patcher:") || l.hasPrefix("tiktok:"))
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// 1.2.0: versions of the mod the owner switched off (GET /versions/status.json, public). The mod reads the same
/// file at launch and every few hours; a revoked version runs as plain TikTok with an «update» screen.
struct VersionStatus: Decodable, Equatable {
    struct Entry: Decodable, Equatable { let at: String?; let by: String? }
    let revoked: [String: Entry]
    let updated: String?

    static let empty = VersionStatus(revoked: [:], updated: nil)

    static func fetch() async throws -> VersionStatus {
        var req = URLRequest(url: URL(string: "\(ReleaseSource.base)/versions/status.json")!)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 20
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return .empty }
        return try JSONDecoder().decode(VersionStatus.self, from: data)
    }
}

enum FeedError: LocalizedError {
    case notFound, rateLimited(Date?), http(Int), offline(String)
    /// 1.4.21 (review P1): the feed came without the server's signature (or a wrong one): nothing in it is used.
    case unsigned

    var errorDescription: String? {
        switch self {
        case .notFound:
            return T("Сервер обновлений %@ пока пуст или недоступен.", ReleaseSource.slug)
        case .rateLimited(let reset):
            if let reset {
                return T("Сервер ограничил запросы. Попробуй после %@.",
                         DateFormatter.localizedString(from: reset, dateStyle: .none, timeStyle: .short))
            }
            return T("Сервер ограничил запросы. Попробуй через час.")
        case .http(let code):
            return T("Сервер обновлений ответил ошибкой %@.", String(code))
        case .offline(let why):
            return T("Нет связи с сервером обновлений: %@", why)
        case .unsigned:
            return T("Список версий не прошёл проверку подписи сервера. Проверь VPN или прокси и обнови ещё раз.")
        }
    }
}

enum ReleaseFeed {
    static func fetch() async throws -> [GHRelease] {
        var req = URLRequest(url: ReleaseSource.feedURL)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await URLSession.shared.data(for: req)
        } catch {
            throw FeedError.offline(error.localizedDescription)
        }
        guard let http = resp as? HTTPURLResponse else { throw FeedError.http(-1) }
        switch http.statusCode {
        case 200: break
        case 404: throw FeedError.notFound
        case 403, 429:
            let reset = http.value(forHTTPHeaderField: "X-RateLimit-Reset").flatMap(TimeInterval.init)
                .map { Date(timeIntervalSince1970: $0) }
            throw FeedError.rateLimited(reset)
        default: throw FeedError.http(http.statusCode)
        }
        guard ResponseSignature.verify(data, resp, path: ReleaseSource.feedURL.path) else { throw FeedError.unsigned }
        return try decode(data)
    }

    /// Public and beta feeds share the GitHub-release shape.
    static func decode(_ data: Data) throws -> [GHRelease] {
        let dec = JSONDecoder()
        dec.keyDecodingStrategy = .convertFromSnakeCase
        dec.dateDecodingStrategy = .iso8601
        return try dec.decode([GHRelease].self, from: data)
            .filter { !$0.draft && $0.modPackage != nil }
            .sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
    }
}

enum VersionOrder {
    /// Numeric comparison of dotted versions ("0.10.0" > "0.9.3"); non-numeric parts compare as text.
    static func isNewer(_ a: String, than b: String) -> Bool {
        let pa = a.split(whereSeparator: { $0 == "." || $0 == "-" })
        let pb = b.split(whereSeparator: { $0 == "." || $0 == "-" })
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? String(pa[i]) : "0"
            let y = i < pb.count ? String(pb[i]) : "0"
            if let nx = Int(x), let ny = Int(y) {
                if nx != ny { return nx > ny }
            } else if x != y {
                return x > y
            }
        }
        return false
    }
}
