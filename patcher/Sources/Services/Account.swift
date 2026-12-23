// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import CryptoKit
import Foundation
import SwiftUI
import UIKit

// 1.3.0 (owner 24.11): an account in Sky Patcher is the TikTok account SkyTok is logged in with. The patcher opens
// skytok://patcher-login?code=…, the mod asks «Войти в Sky Patcher как @handle?» and sends the profile to the server,
// then opens skytokpatcher://login?code=… and the patcher takes the session (server/vps/accounts.mjs).

struct BadgeInfo: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let symbol: String
    let c: [String]
    let img: String?
}

struct UserStyle: Codable, Equatable {
    let nick: [String]?
    let badges: [BadgeInfo]
}

struct TelegramLink: Codable, Equatable {
    let username: String?
    let name: String?
}

/// A profile as others see it (reviews, the author of a product).
struct PublicUser: Codable, Equatable, Identifiable {
    let uid: String
    let handle: String
    let nick: String
    let avatar: String?
    let style: UserStyle?
    let tg: String?
    // 1.4.2 (owner: «кастомить профиль, описание, все отзывы твои там отображаются»)
    var bio: String? = nil
    var reviews: [UserReview]? = nil
    var id: String { uid }
}

struct UserReview: Codable, Equatable, Identifiable {
    let product: String
    let name: String
    let stars: Int
    let text: String
    let at: String
    var id: String { product }
}

/// The signed-in user's own profile.
struct AccountUser: Codable, Equatable {
    let uid: String
    let handle: String
    let nick: String
    let avatar: String?
    let style: UserStyle?
    let tg: TelegramLink?
    let hideTg: Bool
    var bio: String? = nil

    var asPublic: PublicUser {
        PublicUser(uid: uid, handle: handle, nick: nick, avatar: avatar, style: style, tg: hideTg ? nil : tg?.username, bio: bio)
    }
}

struct Rating: Codable, Equatable {
    let avg: Double
    let count: Int
    let dist: [Int]
    static let empty = Rating(avg: 0, count: 0, dist: [0, 0, 0, 0, 0])
}

struct Review: Codable, Equatable, Identifiable {
    let uid: String
    let stars: Int
    let text: String
    let at: String
    let edited: String?
    let user: PublicUser
    // 1.4.1 (owner 05.12): reactions for everyone, pin / reply / «небесному понравилось» from the owner.
    var likes: Int? = 0
    var dislikes: Int? = 0
    var mine: String? = nil
    var pinned: Bool? = false
    var reply: OwnerReply? = nil
    var liked: Bool? = false
    struct OwnerReply: Codable, Equatable { let text: String; let at: String }
    var id: String { uid }

    var date: Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: edited ?? at)
    }
}

struct ReviewsPage: Codable, Equatable {
    let summary: Rating
    var items: [Review]
}

struct Product: Codable, Equatable, Identifiable {
    struct Author: Codable, Equatable { let name: String; let uid: String? }
    let id: String
    let name: String
    let kind: String
    let icon: String?
    let author: Author
    let telegram: String?
    let source: String?
    let description: [String: String]
    var verified: Bool? = nil
    var rating: Rating?
    /// 1.4.22 (server store.mjs): the author's banner, a site link, and whether it came from a submission.
    var banner: String? = nil
    var site: String? = nil
    var community: Bool? = nil
    /// 1.4.23: «Sky» (the first tab: our own and what the owner put there), a short line, the licence, the bundle
    /// (for apps from requests), and the author's buttons on the page.
    var official: Bool? = nil
    var summary: [String: String]? = nil
    var license: String? = nil
    var bundle: String? = nil
    var buttons: [PageButton]? = nil
    /// In «Непроверенные» (/store/unreviewed.json): nobody has reviewed it yet.
    var unreviewed: Bool? = nil

    var localizedDescription: String {
        description[L10n.language.rawValue] ?? description["ru"] ?? description.values.first ?? ""
    }
    /// The line under the name in a list: the summary when there is one, else the description.
    var localizedSummary: String {
        let s = summary?[L10n.language.rawValue] ?? summary?["ru"] ?? summary?.values.first ?? ""
        return s.isEmpty ? localizedDescription : s
    }
    /// In the «Sky» tab: the built-in ones and those the owner put there.
    var isSky: Bool { official == true || community != true }
    /// «Все» is ordered by reviews: the average, then how many there are.
    var reviewScore: (Double, Int) { (rating.map { $0.count > 0 ? $0.avg : 0 } ?? 0, rating?.count ?? 0) }

    /// Shown before the catalog comes from the server, and when it can't be reached.
    static let skytok = Product(
        id: "skytok", name: "SkyTok", kind: "skytok", icon: nil,
        author: Author(name: "nebeesny", uid: "7555802330240336918"),
        telegram: "https://t.me/SkyTok_Mod", source: "https://git.skytok.site/skytok/SkyTok",
        description: ["ru": "Мод TikTok для iPhone: пропуск рекламы, пароль на приложение и чаты, папки чатов, скачивание видео и фото, значки и свой дизайн.",
                      "en": "A TikTok mod for iPhone: ad skip, a passcode for the app and chats, chat folders, video and photo downloads, badges and your own design.",
                      "uk": "Мод TikTok для iPhone: пропуск реклами, пароль на застосунок і чати, папки чатів, завантаження відео й фото, значки і свій дизайн.",
                      "be": "Мод TikTok для iPhone: пропуск рэкламы, пароль на праграму і чаты, папкі чатаў, спампоўка відэа і фота, значкі і свой дызайн."],
        verified: true, rating: nil)
}

enum AccountError: LocalizedError {
    case server(String), loginRequired, noSkyTok, expired, cancelled

    var errorDescription: String? {
        switch self {
        case .server(let s): return T("Ошибка сервера: %@", s)
        case .loginRequired: return T("Войди в аккаунт ещё раз.")
        case .noSkyTok: return T("SkyTok не открылся. Установи SkyTok 2.1.21 или новее и попробуй снова.")
        case .expired: return T("Вход не подтвердили вовремя. Попробуй ещё раз.")
        case .cancelled: return T("Вход отменён в SkyTok.")
        }
    }
}

enum AccountAPI {
    private static let service = "com.skytok.patcher.account"
    static var base: String { ReleaseSource.base }

    static var session: String? { Keychain.read(service, "session").map { String(decoding: $0, as: UTF8.self) } }
    static func saveSession(_ s: String) { Keychain.write(service, "session", Data(s.utf8)) }
    static func clearSession() { Keychain.delete(service, "session") }

    static func url(_ path: String) -> URL { URL(string: base + path)! }
    static func absolute(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        if path.hasPrefix("https://") { return URL(string: path) }
        return path.hasPrefix("/") ? URL(string: base + path) : nil
    }

    @discardableResult
    static func call(_ method: String, _ path: String, body: [String: Any]? = nil, auth: Bool = false) async throws -> (Data, Int) {
        var req = URLRequest(url: url(path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = method
        if let body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            req.setValue("application/json", forHTTPHeaderField: "content-type")
        }
        if auth {
            guard let s = session else { throw AccountError.loginRequired }
            req.setValue("Bearer \(s)", forHTTPHeaderField: "authorization")
        }
        // 1.4.21 (review P1): the session goes only to the server's own origin, never through a redirect elsewhere
        let (data, resp) = try await SecureHTTP.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 && auth { throw AccountError.loginRequired }
        if code >= 400 && code != 410 && code != 404 {
            let e = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw AccountError.server(e ?? String(code))
        }
        return (data, code)
    }

    static func decode<T: Decodable>(_ t: T.Type, _ data: Data) throws -> T { try JSONDecoder().decode(t, from: data) }

    static func products() async throws -> [Product] {
        let (d, _) = try await call("GET", "/products.json")
        return try decode([Product].self, d)
    }

    static func reviews(_ product: String) async throws -> ReviewsPage {
        // 1.4.1: with the session, when there is one, so the page says which reviews this account liked
        let (d, _) = try await call("GET", "/reviews/\(product).json", auth: session != nil)
        return try decode(ReviewsPage.self, d)
    }

    static func user(_ uid: String) async throws -> PublicUser? {
        let (d, code) = try await call("GET", "/u/\(uid).json")
        return code == 200 ? try decode(PublicUser.self, d) : nil
    }
}

/// Generic-password items of this device only (not in backups, not on other devices).
enum Keychain {
    private static func query(_ service: String, _ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
    static func read(_ service: String, _ account: String) -> Data? {
        var q = query(service, account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }
    static func write(_ service: String, _ account: String, _ data: Data) {
        SecItemDelete(query(service, account) as CFDictionary)
        var add = query(service, account)
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
    static func delete(_ service: String, _ account: String) { SecItemDelete(query(service, account) as CFDictionary) }
}

@MainActor
final class AccountStore: ObservableObject {
    @Published var user: AccountUser?
    @Published var isOwner = false
    @Published var loggingIn = false
    /// 1.4.3 (server 2.1.63): the code SkyTok asks for when the sign-in is confirmed from another network.
    @Published var loginPin: String?
    /// 1.4.7 (owner 06.12: «если патчер не может открыть SkyTok, например он в LiveContainer»): the sign-in waits for
    /// the code to be typed in SkyTok («Войти по коду», server login/manual) instead of failing.
    @Published var manualLogin = false
    @Published var error: String?
    @Published var products: [Product] = [.skytok]
    @Published var reviews: [String: ReviewsPage] = [:]
    @Published var linkingTelegram = false
    /// Signed in, signed out or the profile changed: PatcherModel checks the beta again (it goes by the account's badge).
    var onAccountChange: (() async -> Void)?
    /// 1.3.4: the account was verified in SkyTok when it signed in (the beta needs that).
    @Published var verified = UserDefaults.standard.bool(forKey: "account.verified")

    private var pending: (code: String, secret: String)? { didSet { savePending() } }
    private var pollTask: Task<Void, Never>?
    /// 1.4.16 (owner 10.12: «не работает вход по коду в скайстор, код каждый раз меняется»): one sign-in, and so one code, for
    /// its whole 10 minutes. It is kept on disk (iOS may close SkyStore while the code is typed in SkyTok), a new tap on
    /// «Войти» reuses it, and SkyTok answering «cancel» no longer ends it: the code can still be typed in SkyTok by hand.
    private struct SavedLogin: Codable { let code: String; let secret: String; let pin: String?; let at: Date }
    private static let savedKey = "account.pendingLogin"
    private static let loginLife: TimeInterval = 9.5 * 60   // the server keeps a sign-in 10 minutes
    private var pendingAt = Date()
    /// 1.4.21 (review P2): the sign-in's secret and PIN live in this device's Keychain (ThisDeviceOnly), not in UserDefaults,
    /// and only while the sign-in lives: cancelled, expired or finished, the entry is gone.
    private static let keychainService = "com.skytok.patcher.account"
    private func savePending() {
        guard let p = pending, let data = try? JSONEncoder().encode(SavedLogin(code: p.code, secret: p.secret, pin: loginPin, at: pendingAt))
        else { Keychain.delete(Self.keychainService, Self.savedKey); return }
        Keychain.write(Self.keychainService, Self.savedKey, data)
    }
    private static func savedLogin() -> SavedLogin? {
        UserDefaults.standard.removeObject(forKey: savedKey)   // 1.4.20 and older kept it here
        guard let d = Keychain.read(keychainService, savedKey), let s = try? JSONDecoder().decode(SavedLogin.self, from: d) else { return nil }
        let age = Date().timeIntervalSince(s.at)
        guard age >= -60, age < loginLife else { Keychain.delete(keychainService, savedKey); return nil }
        return s
    }
    private var people: [String: PublicUser] = [:]

    static let sessionCheck = Notification.Name("skystore.sessionCheck")
    private var sessionObserver: NSObjectProtocol?

    init() {
        sessionObserver = NotificationCenter.default.addObserver(forName: Self.sessionCheck, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        if let d = UserDefaults.standard.data(forKey: "account.user") { user = try? JSONDecoder().decode(AccountUser.self, from: d) }
        isOwner = UserDefaults.standard.bool(forKey: "account.owner")
        if AccountAPI.session == nil { user = nil }
        // a sign-in still running when SkyStore was closed goes on with the same code
        if let s = Self.savedLogin() {
            pendingAt = s.at
            loginPin = s.pin
            pending = (s.code, s.secret)
            loggingIn = true
            manualLogin = s.pin != nil
            poll()
        }
    }

    var loggedIn: Bool { user != nil }

    private func store(_ u: AccountUser?, owner: Bool) {
        user = u
        isOwner = owner
        UserDefaults.standard.set(u.flatMap { try? JSONEncoder().encode($0) }, forKey: "account.user")
        UserDefaults.standard.set(owner, forKey: "account.owner")
    }

    // MARK: Catalog and reviews

    func loadProducts() async {
        if let list = try? await AccountAPI.products(), !list.isEmpty { products = list }
    }

    func loadReviews(_ product: String) async {
        if let page = try? await AccountAPI.reviews(product) {
            reviews[product] = page
            if let i = products.firstIndex(where: { $0.id == product }) { products[i].rating = page.summary }
        }
    }

    func myReview(_ product: String) -> Review? {
        guard let uid = user?.uid else { return nil }
        return reviews[product]?.items.first { $0.uid == uid }
    }

    func sendReview(_ product: String, stars: Int, text: String) async -> Bool {
        do {
            try await AccountAPI.call("POST", "/reviews/\(product)", body: ["stars": stars, "text": text], auth: true)
            Haptics.success()
            await loadReviews(product)
            return true
        } catch { fail(error); return false }
    }

    /// 1.4.1: like / dislike someone's review (the same tap again takes the vote back).
    /// 1.4.22 (owner 18.12): the vote and the counts change at once; the server's answer sets the exact counts, and an
    /// error puts the row back as it was.
    func react(_ product: String, _ r: Review, _ vote: String) async {
        guard user != nil else { return fail(AccountError.loginRequired) }
        guard let i = reviews[product]?.items.firstIndex(where: { $0.uid == r.uid }), let before = reviews[product]?.items[i] else { return }
        let next: String? = before.mine == vote ? nil : vote
        var after = before
        if before.mine == "like" { after.likes = max(0, (after.likes ?? 0) - 1) }
        if before.mine == "dislike" { after.dislikes = max(0, (after.dislikes ?? 0) - 1) }
        if next == "like" { after.likes = (after.likes ?? 0) + 1 }
        if next == "dislike" { after.dislikes = (after.dislikes ?? 0) + 1 }
        after.mine = next
        // 1.4.26 (owner 20.12): the owner's like on Sky products (the author's on an app from requests) is the
        // «понравилось» mark; the server confirms it below
        if let p = products.first(where: { $0.id == product }) {
            let marker: String? = p.community == true ? p.author.uid : (isOwner ? user?.uid : nil)
            if let marker, marker == user?.uid { after.liked = next == "like" }
        }
        withAnimation(Motion.spatialFast) { reviews[product]?.items[i] = after }
        Haptics.selection()
        let at = { self.reviews[product]?.items.firstIndex(where: { $0.uid == r.uid }) }
        do {
            let (d, _) = try await AccountAPI.call("POST", "/reviews/\(product)/react", body: ["uid": r.uid, "vote": next ?? NSNull()], auth: true)
            if let j = try? JSONDecoder().decode(ReactResult.self, from: d), let k = at() {
                reviews[product]?.items[k].likes = j.likes
                reviews[product]?.items[k].dislikes = j.dislikes
                reviews[product]?.items[k].mine = j.mine
                if let liked = j.liked { withAnimation(Motion.spatialFast) { reviews[product]?.items[k].liked = liked } }
            }
        } catch {
            if let k = at() { withAnimation(Motion.spatialFast) { reviews[product]?.items[k] = before } }
            fail(error)
        }
    }

    private struct ReactResult: Codable { let likes: Int; let dislikes: Int; let mine: String?; let liked: Bool? }

    /// 1.4.1: the owner pins a review, answers it or marks «небесному понравилось».
    func ownerAction(_ product: String, _ r: Review, _ body: [String: Any]) async {
        do {
            try await AccountAPI.call("POST", "/reviews/\(product)/owner", body: ["uid": r.uid].merging(body) { $1 }, auth: true)
            Haptics.success()
            await loadReviews(product)
        } catch { fail(error) }
    }

    func deleteReview(_ product: String, uid: String? = nil) async {
        let q = uid.map { "?uid=\($0)" } ?? ""
        do {
            try await AccountAPI.call("DELETE", "/reviews/\(product)\(q)", auth: true)
            await loadReviews(product)
        } catch { fail(error) }
    }

    func person(_ uid: String) async -> PublicUser? {
        if let p = people[uid] { return p }
        let p = try? await AccountAPI.user(uid)
        if let p { people[uid] = p }
        return p ?? nil
    }

    // MARK: Login

    func login() async {
        error = nil
        loggingIn = true
        // the same sign-in while it lives: its code does not change
        if let p = pending, Date().timeIntervalSince(pendingAt) < Self.loginLife,
           let url = URL(string: "skytok://patcher-login?code=\(p.code)") {
            if !(await UIApplication.shared.open(url)), loginPin != nil { manualLogin = true }
            poll()
            return
        }
        let secret = Data((0..<32).map { _ in UInt8.random(in: 0...255) }).map { String(format: "%02x", $0) }.joined()
        let h = SHA256.hash(data: Data(secret.utf8)).map { String(format: "%02x", $0) }.joined()
        do {
            let (d, _) = try await AccountAPI.call("POST", "/account/login/start", body: ["h": h])
            let obj = try JSONSerialization.jsonObject(with: d) as? [String: Any]
            guard let code = obj?["code"] as? String,
                  let url = URL(string: "skytok://patcher-login?code=\(code)") else { throw AccountError.server("code") }
            loginPin = obj?["pin"] as? String
            pendingAt = Date()
            pending = (code, secret)
            manualLogin = false
            let opened = await UIApplication.shared.open(url)
            if !opened {
                guard loginPin != nil else { pending = nil; throw AccountError.noSkyTok }
                manualLogin = true
            }
            poll()
        } catch {
            loggingIn = false
            fail(error)
        }
    }

    func cancelLogin() {
        pollTask?.cancel()
        // 1.4.21: the secret proves this SkyStore started the sign-in (server 18.12 cancels only with it)
        if let p = pending { Task { try? await AccountAPI.call("POST", "/account/login/cancel", body: ["code": p.code, "secret": p.secret]) } }
        pending = nil
        loggingIn = false
        loginPin = nil
        manualLogin = false
    }

    /// skytokpatcher://login?code=… (the mod sends the user back), skytokpatcher://account (back from Telegram).
    func handle(_ url: URL) -> Bool {
        guard url.scheme == "skytokpatcher" || url.scheme == "skystore" else { return false }
        switch url.host {
        case "login":
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            // 1.4.4 (own audit): only the link for this sign-in counts; a foreign link neither cancels nor claims it
            let code = items.first(where: { $0.name == "code" })?.value
            guard let p = pending, code == nil || code == p.code else { return true }
            if items.contains(where: { $0.name == "cancel" }) {
                // SkyTok said no here (not verified yet, or «Нет» in its question): with a code the sign-in waits for it
                // to be typed in SkyTok by hand, instead of ending and making a new code at the next tap
                if loginPin != nil { manualLogin = true; error = nil } else {
                    cancelLogin()
                    error = AccountError.cancelled.localizedDescription
                }
            } else if pending != nil {
                Task { await claim() }
            }
            return true
        case "account", "tg-linked":
            Task { await refresh() }
            return true
        default:
            return false
        }
    }

    /// Called when the patcher comes back to the screen: the user may return by hand, without the mod's link.
    func resumed() {
        if pending != nil { Task { await claim() } }
        if linkingTelegram { linkingTelegram = false; Task { await refresh() } }
        // 1.3.3: back from SkyTok after changing the nick colour or gradient there: show it here too.
        else if user != nil, Date().timeIntervalSince(lastRefresh) > 15 { Task { await refresh() } }
    }

    private var lastRefresh = Date.distantPast

    private func poll() {
        pollTask?.cancel()
        pollTask = Task {
            // 1.4.7: as long as the code lives (a sign-in by hand takes longer); 1.4.16: counted from when it was made
            while Date().timeIntervalSince(pendingAt) < Self.loginLife + 30 {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if Task.isCancelled || pending == nil { return }
                if UIApplication.shared.applicationState == .active { await claim() }
            }
            if pending != nil { pending = nil; loggingIn = false; error = AccountError.expired.localizedDescription }
        }
    }

    private var claiming = false
    private func claim() async {
        guard let p = pending, !claiming else { return }
        claiming = true
        defer { claiming = false }
        do {
            let (d, code) = try await AccountAPI.call("POST", "/account/login/claim", body: ["code": p.code, "secret": p.secret])
            if code == 202 { return }
            pending = nil
            loginPin = nil
            manualLogin = false
            pollTask?.cancel()
            loggingIn = false
            if code == 410 {
                let e = (try? JSONSerialization.jsonObject(with: d) as? [String: Any])?["error"] as? String
                error = (e == "cancelled" ? AccountError.cancelled : AccountError.expired).localizedDescription
                return
            }
            struct Claim: Decodable { let session: String; let user: AccountUser; let owner: Bool; let verified: Bool? }
            let c = try AccountAPI.decode(Claim.self, d)
            AccountAPI.saveSession(c.session)
            withAnimation(.spring()) { store(c.user, owner: c.owner) }
            setVerified(c.verified ?? false)
            Haptics.success()
            await onAccountChange?()
        } catch {
            pending = nil
            loggingIn = false
            fail(error)
        }
    }

    func refresh() async {
        guard AccountAPI.session != nil else { return }
        lastRefresh = Date()
        do {
            struct Me: Decodable { let user: AccountUser; let owner: Bool; let verified: Bool? }
            let (d, _) = try await AccountAPI.call("GET", "/account/me", auth: true)
            let me = try AccountAPI.decode(Me.self, d)
            withAnimation(.spring()) { store(me.user, owner: me.owner) }
            setVerified(me.verified ?? false)
        } catch AccountError.loginRequired {
            AccountAPI.clearSession()
            withAnimation(.spring()) { store(nil, owner: false) }
            await onAccountChange?()
        } catch {}
    }

    func logout() {
        Task { try? await AccountAPI.call("POST", "/account/logout", auth: true) }
        AccountAPI.clearSession()
        withAnimation(.spring()) { store(nil, owner: false) }
        setVerified(false)
        Task { await onAccountChange?() }
    }

    private func setVerified(_ v: Bool) {
        verified = v
        UserDefaults.standard.set(v, forKey: "account.verified")
    }

    // MARK: Telegram

    func linkTelegram() async {
        do {
            let (d, _) = try await AccountAPI.call("POST", "/account/tg/start", auth: true)
            guard let s = (try JSONSerialization.jsonObject(with: d) as? [String: Any])?["url"] as? String,
                  let url = URL(string: s) else { throw AccountError.server("url") }
            linkingTelegram = true
            await UIApplication.shared.open(url)
        } catch { fail(error) }
    }

    func unlinkTelegram() async {
        do {
            try await AccountAPI.call("DELETE", "/account/tg", auth: true)
            await refresh()
        } catch { fail(error) }
    }

    /// 1.4.2: the profile's description (≤ 160 characters; empty removes it).
    func setBio(_ text: String) async -> Bool {
        do {
            try await AccountAPI.call("POST", "/account/settings", body: ["bio": text], auth: true)
            Haptics.success()
            await refresh()
            if let uid = user?.uid { people[uid] = nil }
            return true
        } catch { fail(error); return false }
    }

    func setHideTelegram(_ hide: Bool) async {
        do {
            try await AccountAPI.call("POST", "/account/settings", body: ["hideTg": hide], auth: true)
            await refresh()
        } catch { fail(error) }
    }

    private func fail(_ e: Error) {
        if case AccountError.loginRequired = e {
            AccountAPI.clearSession()
            withAnimation(.spring()) { store(nil, owner: false) }
        }
        error = e.localizedDescription
        Haptics.error()
    }
}
