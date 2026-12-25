// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import Foundation
import SwiftUI
import UIKit

// 1.4.22 (owner 18.12): what the store shows comes from the server (server/vps/store.mjs) instead of a SkyStore release:
// the store's own data (/store/config.json, signed, kept on disk and used when the server can't be reached), apps
// proposed from the store and moderated there, and the authors' icons and banners.

/// /store/config.json. Every field has a default, so an old or partial answer still works.
struct StoreConfig: Codable, Equatable {
    struct Channel: Codable, Equatable { var url: String; var title: [String: String]; var subtitle: [String: String] }
    struct Donate: Codable, Equatable { var url: String?; var stars: String? }
    struct Notice: Codable, Equatable { var id: String; var text: [String: String]; var url: String? }
    struct Submit: Codable, Equatable {
        var enabled = true
        var icon_max_kb = 256
        var banner_max_kb = 600
        var name_max = 40
        var desc_max = 600
    }

    var v = 0
    var channel = Channel(url: "https://t.me/SkyTok_Mod",
                          title: ["ru": "Канал в Telegram", "en": "Telegram channel", "uk": "Канал у Telegram", "be": "Канал у Telegram"],
                          subtitle: ["ru": "Новости и обновления: @SkyTok_Mod", "en": "News and updates: @SkyTok_Mod",
                                     "uk": "Новини та оновлення: @SkyTok_Mod", "be": "Навіны і абнаўленні: @SkyTok_Mod"])
    var donate: Donate? = nil
    var order: [String]? = nil
    var notice: Notice? = nil
    var submit = Submit()

    static func pick(_ m: [String: String]) -> String { m[L10n.language.rawValue] ?? m["ru"] ?? m.values.first ?? "" }

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let def = StoreConfig()
        v = (try? c.decode(Int.self, forKey: .v)) ?? 0
        channel = (try? c.decode(Channel.self, forKey: .channel)) ?? def.channel
        donate = try? c.decode(Donate.self, forKey: .donate)
        order = try? c.decode([String].self, forKey: .order)
        notice = try? c.decode(Notice.self, forKey: .notice)
        submit = (try? c.decode(Submit.self, forKey: .submit)) ?? def.submit
    }
}

/// Read from any view; written on the main actor only (refresh).
final class StoreSettings: ObservableObject {
    static let shared = StoreSettings()
    @Published private(set) var config: StoreConfig

    private static var file: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("store-config.json")
    }

    private init() {
        config = (try? Data(contentsOf: Self.file)).flatMap { try? JSONDecoder().decode(StoreConfig.self, from: $0) } ?? StoreConfig()
    }

    /// The server's copy when it is signed and parses; otherwise the last good one stays.
    @MainActor func refresh() async {
        var req = URLRequest(url: AccountAPI.url("/store/config.json"), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.httpMethod = "GET"
        guard let (data, resp) = try? await SecureHTTP.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              data.count <= 64 * 1024, ResponseSignature.verify(data, resp, path: "/store/config.json"),
              let c = try? JSONDecoder().decode(StoreConfig.self, from: data) else { return }
        if c != config { config = c }
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.file, options: .atomic)
    }
}

// 1.4.23 (owner 19.12: «заявки … с таким же интерфейсом и функциями, как в эталонном сторе»): an app is proposed, then its
// author fills in the page and uploads releases (IPA); moderators look at requests and releases, download an IPA before
// deciding, and the owner puts an app into «Sky» and gives it the check mark. Server: store.mjs.

/// Texts in several languages as the server keeps them: "main" as written, the rest translations.
typealias Texts = [String: String]

struct PageButton: Codable, Equatable, Hashable {
    var title: String
    var url: String?
    var text: String?
}

struct StoreRelease: Codable, Equatable, Identifiable {
    let id: String
    var version: String
    var notes: Texts?
    var beta: Bool?
    var status: String
    var note: String?
    var created: String?
    var size: Int64?
    var sha256: String?
    var ipa_version: String?
    var ipa_build: Int?
    var build: Int?

    private enum CodingKeys: String, CodingKey {
        case id, version, notes, beta, status, note, created, size, sha256, ipa_version, ipa_build, build
    }
}

struct StoreApp: Codable, Equatable, Identifiable {
    let id: String
    let uid: String
    var author_name: String?
    var status: String
    var official: Bool?
    var verified: Bool?
    var test: Bool?
    var name: String
    var bundle: String?
    var source: String?
    var license: String?
    var summary: Texts?
    var description: Texts?
    var buttons: [PageButton]?
    var icon: String?
    var banner: String?
    var note: String?
    var updated: String?
    var releases: [StoreRelease]?

    /// A request without an uploaded version is not sent to the owner yet (25.12).
    var needsVersion: Bool { status == "pending" && !(releases ?? []).contains { $0.status == "pending" || $0.status == "approved" } }
}

/// A release waiting in the queue, with the app it belongs to.
struct QueuedRelease: Decodable, Identifiable {
    struct Brief: Decodable { let id: String; let name: String; let icon: String?; let status: String; let author_name: String? }
    let release: StoreRelease
    let app: Brief
    var id: String { release.id }

    private enum Keys: String, CodingKey { case app }
    init(from d: Decoder) throws {
        release = try StoreRelease(from: d)
        app = try d.container(keyedBy: Keys.self).decode(Brief.self, forKey: .app)
    }
}

struct MyApps: Decodable { let apps: [StoreApp]; let moderator: String?; let waiting: Int? }
struct ModQueue: Decodable { let moderator: String?; let apps: [StoreApp]; let releases: [QueuedRelease] }

enum StoreStatus {
    static func word(_ s: String) -> String {
        switch s {
        case "approved": return T("опубликовано")
        case "pending": return T("на проверке")
        case "rejected": return T("отклонено")
        case "hidden": return T("скрыто")
        case "draft": return T("черновик")
        default: return s
        }
    }
    static func tint(_ s: String) -> Color {
        switch s {
        case "approved": return Palette.success
        case "rejected", "hidden": return Palette.danger
        case "pending": return Palette.warning
        default: return Palette.muted
        }
    }
}

enum StoreAPI {
    private struct AppOne: Decodable { let app: StoreApp }
    private struct Made: Decodable { let id: String }

    static func mine() async throws -> MyApps {
        try AccountAPI.decode(MyApps.self, try await AccountAPI.call("GET", "/store/apps/mine.json", auth: true).0)
    }
    static func app(_ id: String) async throws -> StoreApp {
        try AccountAPI.decode(AppOne.self, try await AccountAPI.call("GET", "/store/apps/\(id).json", auth: true).0).app
    }
    static func propose(name: String, bundle: String, source: String, license: String, summary: String, description: String,
                        icon: Data, banner: Data?, test: Bool) async throws -> String {
        var body: [String: Any] = ["name": name, "bundle": bundle, "source": source, "license": license,
                                   "summary": ["main": summary], "description": ["main": description], "test": test,
                                   "icon": icon.base64EncodedString()]
        if let banner { body["banner"] = banner.base64EncodedString() }
        return try AccountAPI.decode(Made.self, try await AccountAPI.call("POST", "/store/apps", body: body, auth: true).0).id
    }
    static func save(_ id: String, _ fields: [String: Any]) async throws -> StoreApp {
        try AccountAPI.decode(AppOne.self, try await AccountAPI.call("POST", "/store/apps/\(id)", body: fields, auth: true).0).app
    }
    static func newRelease(_ id: String, version: String, notes: Texts, beta: Bool) async throws -> String {
        let body: [String: Any] = ["version": version, "notes": notes, "beta": beta]
        return try AccountAPI.decode(Made.self, try await AccountAPI.call("POST", "/store/apps/\(id)/releases", body: body, auth: true).0).id
    }
    static func queue() async throws -> ModQueue {
        try AccountAPI.decode(ModQueue.self, try await AccountAPI.call("GET", "/store/queue.json", auth: true).0)
    }
    static func all(status: String, query: String) async throws -> [StoreApp] {
        var c = URLComponents()
        c.queryItems = [URLQueryItem(name: "status", value: status), URLQueryItem(name: "q", value: query)]
        struct List: Decodable { let apps: [StoreApp] }
        return try AccountAPI.decode(List.self, try await AccountAPI.call("GET", "/store/admin/apps.json" + (c.string ?? ""), auth: true).0).apps
    }
    /// approve | reject | hide | official | unofficial | verify | unverify
    static func judgeApp(_ id: String, _ action: String, note: String = "") async throws -> StoreApp {
        try AccountAPI.decode(AppOne.self, try await AccountAPI.call("POST", "/store/admin/apps/\(id)",
                                                                       body: ["action": action, "note": note], auth: true).0).app
    }
    /// The app, its releases and files leave the server (moderators; the owner for anyone's).
    static func delete(_ id: String) async throws {
        try await AccountAPI.call("POST", "/store/admin/apps/\(id)", body: ["action": "delete"], auth: true)
    }
    static func judgeRelease(_ rid: String, _ action: String, note: String = "") async throws {
        try await AccountAPI.call("POST", "/store/admin/releases/\(rid)", body: ["action": action, "note": note], auth: true)
    }

    /// icon / banner as prepared pictures; removeBanner takes the banner away.
    static func setMedia(_ product: String, icon: Data?, banner: Data?, removeBanner: Bool = false) async throws {
        var body: [String: Any] = [:]
        if let icon { body["icon"] = icon.base64EncodedString() }
        if let banner { body["banner"] = banner.base64EncodedString() } else if removeBanner { body["banner"] = NSNull() }
        try await AccountAPI.call("POST", "/store/products/\(product)/media", body: body, auth: true)
    }

    /// The server's error codes in words.
    static func message(_ e: Error) -> String {
        guard case AccountError.server(let code) = e else { return e.localizedDescription }
        switch code {
        case "bad_name": return T("Название: от 2 до 40 знаков.")
        case "bad_bundle": return T("Bundle ID вида com.example.app.")
        case "bundle_taken": return T("Приложение с таким Bundle ID уже есть в SkyStore.")
        case "bundle_mismatch": return T("Bundle ID в этом IPA не совпадает с приложением.")
        case "bad_link": return T("Ссылки только https.")
        case "bad_version": return T("Нужна версия.")
        case "bad_buttons": return T("Кнопка: надпись до 30 знаков и ссылка https или текст.")
        case "too_long": return T("Слишком длинный текст.")
        case "bad_icon", "bad_icon_size": return T("Иконка: квадратная картинка PNG или JPEG от 64 до 2048 точек.")
        case "bad_banner", "bad_banner_size": return T("Баннер: широкая картинка, от 480 точек в ширину, в 1,5–3,5 раза шире высоты.")
        case "bad_ipa": return T("Это не IPA или в нём нет Info.plist.")
        case "bad_size": return T("Файл больше 400 МБ.")
        case "app_closed": return T("Заявка отклонена, загружать выпуски нельзя.")
        case "already_published": return T("Этот выпуск уже опубликован.")
        case "too_many_pending": return T("Уже 3 заявки ждут проверки. Дождись ответа.")
        case "too_many_today", "too_many": return T("Слишком много заявок. Попробуй завтра.")
        case "no_release": return T("У приложения ещё нет загруженной версии.")
        case "app_first": return T("Сначала владелец одобряет само приложение.")
        case "own_submission": return T("Своё приложение одобряет владелец.")
        case "owner_only": return T("Это может только владелец.")
        case "not_pending": return T("Выпуск уже проверили.")
        case "gone": return T("Файла больше нет на сервере.")
        case "forbidden": return T("Нет прав на это действие.")
        default:
            if code.hasPrefix("publish_failed") { return T("Сервер не смог опубликовать IPA: %@", String(code.dropFirst(15))) }
            return e.localizedDescription
        }
    }
}

/// A release's IPA to and from the server, with progress. Up in parts of 64 MB (the CDN takes 100 MB a request at most),
/// down to a temporary file. The session goes only to the server's own origin (SecureHTTP rules).
final class IPATransfer: NSObject, URLSessionTaskDelegate, URLSessionDownloadDelegate {
    static let partSize: Int64 = 64 * 1024 * 1024
    private lazy var session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
    private var onProgress: ((Double) -> Void)?
    private var base: Int64 = 0
    private var total: Int64 = 1
    private var downloaded: CheckedContinuation<URL, Error>?
    private var task: URLSessionTask?

    func cancel() { task?.cancel() }

    private func authorized(_ path: String, _ method: String) throws -> URLRequest {
        guard let s = AccountAPI.session else { throw AccountError.loginRequired }
        var req = URLRequest(url: AccountAPI.url(path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 120)
        req.httpMethod = method
        req.setValue("Bearer \(s)", forHTTPHeaderField: "authorization")
        guard TrustedOrigin.isTrusted(req.url) else { throw SecureHTTP.Refused.untrusted(req.url?.host ?? "?") }
        return req
    }

    /// Sends the file; the answer of the last part says whether it went out at once (the owner's) or waits.
    func upload(_ file: URL, release rid: String, progress: @escaping (Double) -> Void) async throws -> String {
        let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.int64Value ?? 0
        guard size > 0 else { throw AccountError.server("bad_ipa") }
        guard size <= 400 * 1024 * 1024 else { throw AccountError.server("bad_size") }
        onProgress = progress
        total = size
        let parts = Int((size + Self.partSize - 1) / Self.partSize)
        let input = try FileHandle(forReadingFrom: file)
        defer { try? input.close() }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("part-\(rid).bin")
        defer { try? FileManager.default.removeItem(at: tmp) }
        var answer = Data()
        for i in 0..<parts {
            try Task.checkCancellation()
            try input.seek(toOffset: UInt64(Int64(i) * Self.partSize))
            let chunk = try input.read(upToCount: Int(Self.partSize)) ?? Data()
            try chunk.write(to: tmp)
            var req = try authorized("/store/releases/\(rid)/file", "PUT")
            req.setValue(String(i), forHTTPHeaderField: "x-part")
            req.setValue(String(parts), forHTTPHeaderField: "x-parts")
            req.setValue("application/octet-stream", forHTTPHeaderField: "content-type")
            base = Int64(i) * Self.partSize
            let (data, resp) = try await withTaskCancellationHandler {
                try await session.upload(for: req, fromFile: tmp)
            } onCancel: { [weak self] in self?.task?.cancel() }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code >= 400 {
                let e = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
                throw code == 401 ? AccountError.loginRequired : AccountError.server(e ?? String(code))
            }
            answer = data
        }
        DispatchQueue.main.async { progress(1) }
        return ((try? JSONSerialization.jsonObject(with: answer) as? [String: Any])?["status"] as? String) ?? "pending"
    }

    /// A release's IPA before it is published (its author, moderators) into a temporary file named after it.
    func download(release rid: String, name: String, progress: @escaping (Double) -> Void) async throws -> URL {
        let req = try authorized("/store/releases/\(rid)/file", "GET")
        onProgress = progress
        let file = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<URL, Error>) in
                downloaded = c
                let t = session.downloadTask(with: req)
                task = t
                t.resume()
            }
        } onCancel: { [weak self] in self?.task?.cancel() }
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.moveItem(at: file, to: dest)
        return dest
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64,
                    totalBytesExpectedToSend: Int64) {
        self.task = task
        let done = Double(base + totalBytesSent) / Double(max(total, 1))
        DispatchQueue.main.async { self.onProgress?(min(done, 1)) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let done = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        DispatchQueue.main.async { self.onProgress?(done) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let code = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        let c = downloaded
        downloaded = nil
        guard code == 200 else {
            c?.resume(throwing: code == 401 ? AccountError.loginRequired : AccountError.server(code == 410 ? "gone" : code == 403 ? "forbidden" : String(code)))
            return
        }
        // the file is removed when this returns: keep it under another name first
        let keep = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do { try FileManager.default.moveItem(at: location, to: keep); c?.resume(returning: keep) } catch { c?.resume(throwing: error) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, let c = downloaded else { return }
        downloaded = nil
        c.resume(throwing: (error as NSError).code == NSURLErrorCancelled ? CancellationError() : error)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(TrustedOrigin.sameOrigin(task.originalRequest?.url, request.url) ? request : nil)
    }
}

/// Pictures made fit for the server's rules before they are sent: an icon square (cropped to the centre, 512 points),
/// a banner 16:9; JPEG, smaller until it fits the size limit.
enum PictureFit {
    static func icon(_ data: Data, maxKB: Int = 256) -> Data? {
        guard let img = UIImage(data: data) else { return nil }
        let side = min(img.size.width, img.size.height)
        let crop = CGRect(x: (img.size.width - side) / 2, y: (img.size.height - side) / 2, width: side, height: side)
        return encode(render(img, crop: crop, to: CGSize(width: 512, height: 512)), maxKB: maxKB)
    }

    /// 16:9 as in the reference (the cover), cropped around the centre, 1280 × 720 at most.
    static func banner(_ data: Data, maxKB: Int = 600) -> Data? {
        guard let img = UIImage(data: data) else { return nil }
        let w = img.size.width, h = img.size.height
        var crop = CGRect(origin: .zero, size: img.size)
        if w / h > 16 / 9 { let nw = h * 16 / 9; crop = CGRect(x: (w - nw) / 2, y: 0, width: nw, height: h) }
        else { let nh = w * 9 / 16; crop = CGRect(x: 0, y: (h - nh) / 2, width: w, height: nh) }
        let outW = min(1280, max(640, crop.width))
        return encode(render(img, crop: crop, to: CGSize(width: outW, height: (outW * 9 / 16).rounded())), maxKB: maxKB)
    }

    private static func render(_ img: UIImage, crop: CGRect, to size: CGSize) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in
            let sx = size.width / crop.width, sy = size.height / crop.height
            img.draw(in: CGRect(x: -crop.minX * sx, y: -crop.minY * sy, width: img.size.width * sx, height: img.size.height * sy))
        }
    }

    private static func encode(_ img: UIImage, maxKB: Int) -> Data? {
        for q in stride(from: 0.9, through: 0.4, by: -0.1) {
            if let d = img.jpegData(compressionQuality: q), d.count <= maxKB * 1024 { return d }
        }
        return nil
    }
}
