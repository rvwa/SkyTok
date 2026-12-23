// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import CryptoKit
import Foundation
import SwiftUI
import UIKit

// 1.4.0 (owner 04.12): SkyStore also hands out whole apps (SkyClient first). The first install takes the full IPA from
// the server; an update downloads only a delta (the files that changed inside the app) and lays it over the copy kept
// here, checks every file's SHA-256 and signs the result. No copy, a different base, or any error: the full IPA.
// Server side: server/releases-worker (feeds) and patcher/release/release-app.sh (builds the delta).

/// One build of an app in a channel feed (/apps/<id>/releases.json, /beta/apps/<id>/releases.json).
struct AppRelease: Decodable, Identifiable, Equatable {
    struct File: Decodable, Equatable {
        let name: String
        let size: Int64
        let sha256: String
        let url: String
    }

    struct Delta: Decodable, Equatable {
        let fromBuild: Int
        let name: String
        let size: Int64
        let sha256: String
        let url: String
    }

    let version: String
    let build: Int
    let publishedAt: Date?
    let notes: [String: String]?
    let bundleId: String
    let ipa: File
    let delta: Delta?

    var id: String { "\(version)-\(build)" }

    var localizedNotes: String {
        guard let n = notes else { return "" }
        return n[L10n.language.rawValue] ?? n["ru"] ?? n.values.first ?? ""
    }
}

enum AppFeedAPI {
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    static func absolute(_ path: String) -> URL? {
        path.hasPrefix("https://") ? URL(string: path) : URL(string: ReleaseSource.base + path)
    }

    static func releases(_ appID: String, beta: Bool) async throws -> [AppRelease] {
        let url = URL(string: "\(ReleaseSource.base)\(beta ? "/beta" : "")/apps/\(appID)/releases.json")!
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 20
        if beta {
            guard let t = BetaAccess.credential else { throw BetaError.loginRequired }
            (await BetaAccess.signedHeaders(t, method: "GET", url: url)).forEach { req.setValue($1, forHTTPHeaderField: $0) }
        }
        let (data, resp): (Data, URLResponse)
        if beta { (data, resp) = try await SecureHTTP.data(for: req) } else { (data, resp) = try await URLSession.shared.data(for: req) }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
        if code == 404 { return [] }
        guard code == 200 else { throw BetaError.server(String(code)) }
        // 1.4.21 (review P1): an app's checksums count only from a feed the server signed
        guard ResponseSignature.verify(data, resp, path: url.path) else { throw FeedError.unsigned }
        return try decoder.decode([AppRelease].self, from: data).sorted { $0.build > $1.build }
    }

    // 1.4.1 (owner 05.12): the owner runs an app's channels from SkyStore (beta.js admin/apps/…, app-release.py).
    struct AdminFailure: Decodable { let error: String }

    private static func admin(_ path: String, method: String = "POST", body: Data?, contentType: String, extra: [String: String] = [:]) async throws -> Data {
        guard let t = BetaAccess.credential else { throw BetaError.loginRequired }
        let url = URL(string: "\(ReleaseSource.base)/beta/admin/apps/\(path)")!
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 600)
        req.httpMethod = method
        req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        extra.forEach { req.setValue($1, forHTTPHeaderField: $0) }
        (await BetaAccess.signedHeaders(t, method: method, url: url)).forEach { req.setValue($1, forHTTPHeaderField: $0) }
        let (data, resp) = try await SecureHTTP.upload(for: req, from: body ?? Data())
        let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
        guard code == 200 else {
            throw BetaError.server((try? JSONDecoder().decode(AdminFailure.self, from: data).error) ?? String(code))
        }
        return data
    }

    static func upload(_ appID: String, ipa: URL, channel: String, notes: String) async throws {
        let data = try Data(contentsOf: ipa)
        let n = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let header = n.isEmpty ? [:] : ["x-skytok-notes": (try? JSONSerialization.data(withJSONObject: ["ru": n]))?.base64EncodedString() ?? ""]
        _ = try await admin("\(appID)/upload?channel=\(channel)", body: data, contentType: "application/octet-stream", extra: header)
    }

    static func promote(_ appID: String, build: Int) async throws {
        _ = try await admin("\(appID)/promote", body: try JSONSerialization.data(withJSONObject: ["build": build]), contentType: "application/json")
    }

    static func remove(_ appID: String, channel: String, build: Int) async throws {
        _ = try await admin("\(appID)/remove", body: try JSONSerialization.data(withJSONObject: ["channel": channel, "build": build]),
                            contentType: "application/json")
    }

    /// Beta files need the same headers as the beta feed.
    static func headers(for url: URL) async -> [String: String] {
        guard BetaAccess.isBetaURL(url), let t = BetaAccess.credential else { return [:] }
        return await BetaAccess.signedHeaders(t, method: "GET", url: url)
    }
}

/// What a delta zip says: the new app's complete file list with hashes; only new or changed files ride in payload/.
private struct DeltaManifest: Decodable {
    let format: Int
    let app: String
    let fromBuild: Int
    let toBuild: Int
    let files: [String: String]
    let modes: [String: Int]?
    let dirs: [String]?
}

private struct BaseInfo: Codable {
    let app: String       // "SkyClient.app"
    let version: String
    let build: Int
}

struct InstalledApp: Codable, Equatable {
    let version: String
    let build: Int
    let beta: Bool
    let date: Date
}

enum AppPhase: Equatable {
    case idle
    case downloading(received: Int64, total: Int64, delta: Bool)
    case assembling                         // laying the delta over the kept copy, checking hashes
    case signing
    case packing(Double)
    case waitingForInstaller
    case transferring(sent: Int64, total: Int64)
    case installing                         // iOS has the file
    case exported(URL)
    case failed(String)

    var isBusy: Bool {
        switch self {
        case .idle, .installing, .exported, .failed: return false
        default: return true
        }
    }
}

enum AppInstallMode { case install, export }

@MainActor
final class AppInstaller: ObservableObject, Identifiable {
    let id: String            // product id, e.g. "skyclient"
    let title: String

    @Published var releases: [AppRelease] = []
    @Published var betaReleases: [AppRelease] = []
    @Published var feedError: String?
    @Published var loading = false
    @Published var phase: AppPhase = .idle
    @Published private(set) var installed: InstalledApp?
    /// The delta was refused and the full IPA was taken (shown on the card as a quiet note).
    @Published var fellBackToFull = false

    /// Set by the root view: frees the 127.0.0.1 port when SkyTok's own install is not using it.
    var claimPort: () -> Bool = { true }

    private let server = LocalServer()
    private var job: Task<Void, Never>?
    private var serverStop: Task<Void, Never>?

    init(id: String, title: String) {
        self.id = id
        self.title = title
        if let d = UserDefaults.standard.data(forKey: "app.\(id).installed") {
            installed = try? JSONDecoder().decode(InstalledApp.self, from: d)
        }
    }

    private var dir: URL { AppPaths.storage.appendingPathComponent("Apps/\(id)", isDirectory: true) }
    private var baseDir: URL { dir.appendingPathComponent("base", isDirectory: true) }
    private var baseInfoURL: URL { dir.appendingPathComponent("base.json") }
    private var work: URL { FileManager.default.temporaryDirectory.appendingPathComponent("app-\(id)", isDirectory: true) }

    private var base: BaseInfo? {
        guard let d = try? Data(contentsOf: baseInfoURL), let b = try? JSONDecoder().decode(BaseInfo.self, from: d),
              FileManager.default.fileExists(atPath: baseDir.appendingPathComponent(b.app).path) else { return nil }
        return b
    }

    var latest: AppRelease? { releases.first }

    func updateAvailable(beta: Bool = false) -> Bool {
        guard let i = installed, let top = (beta ? betaReleases : releases).first else { return false }
        return top.build > i.build
    }

    func isInstalled(_ r: AppRelease) -> Bool { installed?.build == r.build }

    /// Bytes this update will download: the delta when the kept copy fits it, else the whole IPA.
    func downloadSize(_ r: AppRelease) -> (bytes: Int64, delta: Bool) {
        if let d = r.delta, base?.build == d.fromBuild { return (d.size, true) }
        return (r.ipa.size, false)
    }

    /// 1.4.1 (owner: «SkyClient не качается, пишет cancelled»): the feed was fetched inside the view's own task, which
    /// SwiftUI cancels whenever the screen is redrawn or left — URLSession then failed with «cancelled» and the store
    /// showed no version. The fetch now runs on its own, and a cancelled one is not an error.
    func refresh(beta: Bool) async {
        loading = true
        defer { loading = false }
        let id = self.id
        // 1.4.2 (owner: still «отменено»): a request cancelled under us is tried again (up to 3 times) and never shown as
        // an error; the list keeps what it had.
        for attempt in 0..<3 {
            do {
                let list = try await Task.detached(priority: .userInitiated) { try await AppFeedAPI.releases(id, beta: beta) }.value
                if beta { betaReleases = list } else { releases = list }
                feedError = nil
                return
            } catch let e as URLError where e.code == .cancelled {
                BuildLog.add("app feed \(id) \(beta ? "beta" : "public"): cancelled (try \(attempt + 1))")
                try? await Task.sleep(nanoseconds: 400_000_000)
            } catch is CancellationError {
                try? await Task.sleep(nanoseconds: 400_000_000)
            } catch {
                feedError = T("Не удалось загрузить версии: %@", error.localizedDescription)
                return
            }
        }
    }

    func cancel() {
        job?.cancel()
        job = nil
        stopServer()
        phase = .idle
    }

    func dismissResult() { if !phase.isBusy { phase = .idle } }

    /// 1.4.13: the bundle ID this install signs with (the app's own, or under a wildcard profile's prefix).
    private var signBundleID = ""

    /// Install (certificate) or export (ad-hoc IPA for the user's own installer).
    func start(_ r: AppRelease, beta: Bool, mode: AppInstallMode, identity: SigningIdentity?) {
        guard !phase.isBusy else { return }
        signBundleID = r.bundleId
        if mode == .install {
            guard let identity else { return fail(T("Сначала добавь сертификат.")) }
            // a wildcard profile of another prefix: under it; any other profile: the app's own ID, as SkyTok (1.4.14)
            let fit = identity.provision.fittingBundleID(for: r.bundleId) ?? r.bundleId
            signBundleID = fit
            if fit != r.bundleId { BuildLog.add("app \(id): signed as \(fit) (profile \(identity.provision.appIDPattern))") }
            guard claimPort() else { return fail(T("Сейчас идёт установка SkyTok. Дождись её конца.")) }
        }
        Haptics.tap()
        fellBackToFull = false
        BuildLog.begin("app \(id) \(r.version) (\(r.build)) \(mode == .install ? "install" : "export")\(beta ? " beta" : "")")
        job = Task { [weak self] in await self?.run(r, beta: beta, mode: mode) }
    }

    private func run(_ r: AppRelease, beta: Bool, mode: AppInstallMode) async {
        let fm = FileManager.default
        try? fm.removeItem(at: work)
        do {
            try fm.createDirectory(at: work, withIntermediateDirectories: true)
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            // 1. The unsigned app at its new version, kept as the base for the next delta.
            var app: String?
            if let d = r.delta, let b = base, b.build == d.fromBuild {
                do {
                    app = try await applyDelta(d, base: b, to: r)
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    BuildLog.add("delta refused: \(error.localizedDescription) — full IPA")
                    fellBackToFull = true
                }
            }
            if app == nil { app = try await takeFull(r) }
            guard let app else { throw PatchError.failed(T("Не удалось собрать приложение.")) }
            try Task.checkCancellation()

            // 2. Sign a copy (the kept base stays unsigned, as the next delta expects).
            phase = .signing
            let signRoot = work.appendingPathComponent("sign", isDirectory: true)
            let payload = signRoot.appendingPathComponent("Payload", isDirectory: true)
            try fm.createDirectory(at: payload, withIntermediateDirectories: true)
            try fm.copyItem(at: baseDir.appendingPathComponent(app), to: payload.appendingPathComponent(app))
            try fm.createDirectory(at: AppPaths.builtDir, withIntermediateDirectories: true)
            let output = AppPaths.builtDir.appendingPathComponent(
                "\(title)-\(r.version)\(mode == .export ? "-unsigned" : "").ipa")
            try? fm.removeItem(at: output)
            let creds = mode == .install ? try CertificateStore.materialize() : nil
            defer { creds?.wipe() }
            try await IPAPatcher.signApp(folder: signRoot, output: output, credentials: creds,
                                         bundleID: mode == .install && signBundleID != r.bundleId ? signBundleID : nil,
                                         zipLevel: mode == .install ? 0 : 1,
                                         onStage: { stage in
                                             Task { @MainActor [weak self] in
                                                 if stage == .zip { self?.phase = .packing(0) }
                                             }
                                         },
                                         onProgress: { f in
                                             Task { @MainActor [weak self] in
                                                 if case .packing = self?.phase { self?.phase = .packing(f) }
                                             }
                                         })
            creds?.wipe()
            PatcherModel.discardInBackground(work)
            try Task.checkCancellation()

            if mode == .export {
                phase = .exported(output)
                Haptics.success()
                return
            }
            try await install(output, r, beta: beta)
        } catch is CancellationError {
            PatcherModel.discardInBackground(work)
            phase = .idle
        } catch {
            PatcherModel.discardInBackground(work)
            BuildLog.add("app \(id) failed: \(error.localizedDescription)")
            stopServer()
            fail(error.localizedDescription)
        }
    }

    // MARK: Full IPA

    private func takeFull(_ r: AppRelease) async throws -> String {
        guard let url = AppFeedAPI.absolute(r.ipa.url) else { throw PatchError.failed(T("Неверная ссылка на файл.")) }
        let fm = FileManager.default
        try FileChecks.ensureSpace(forPatching: r.ipa.size, stored: true)
        let file = work.appendingPathComponent("full.ipa")
        try await download(url, to: file, size: r.ipa.size, sha256: r.ipa.sha256, delta: false)
        phase = .assembling
        let unz = work.appendingPathComponent("full", isDirectory: true)
        try await Task.detached(priority: .userInitiated) { try IPAPatcher.unzip(file, to: unz) }.value
        try? fm.removeItem(at: file)
        let payload = unz.appendingPathComponent("Payload", isDirectory: true)
        guard let app = (try fm.contentsOfDirectory(atPath: payload.path)).first(where: { $0.hasSuffix(".app") }) else {
            throw PatchError.failed(T("В IPA нет приложения."))
        }
        try replaceBase(with: payload.appendingPathComponent(app), app: app, r)
        return app
    }

    // MARK: Delta

    private func applyDelta(_ d: AppRelease.Delta, base b: BaseInfo, to r: AppRelease) async throws -> String {
        guard let url = AppFeedAPI.absolute(d.url) else { throw PatchError.failed("bad delta url") }
        let file = work.appendingPathComponent("delta.zip")
        try await download(url, to: file, size: d.size, sha256: d.sha256, delta: true)
        phase = .assembling
        let unz = work.appendingPathComponent("delta", isDirectory: true)
        try await Task.detached(priority: .userInitiated) { try IPAPatcher.unzip(file, to: unz) }.value
        let manifest = try JSONDecoder.snake.decode(DeltaManifest.self, from: Data(contentsOf: unz.appendingPathComponent("delta.json")))
        guard manifest.format == 1, manifest.fromBuild == b.build, manifest.toBuild == r.build, manifest.app == b.app,
              Self.safeName(manifest.app) else {
            throw PatchError.failed("delta does not fit the kept copy")
        }
        let baseApp = baseDir.appendingPathComponent(b.app)
        let newApp = work.appendingPathComponent("new", isDirectory: true).appendingPathComponent(manifest.app)
        try await Task.detached(priority: .userInitiated) {
            try Self.assemble(manifest, base: baseApp, delta: unz, into: newApp)
        }.value
        try replaceBase(with: newApp, app: manifest.app, r)
        BuildLog.add("delta applied: \(manifest.files.count) files")
        return manifest.app
    }

    /// The new tree, file by file: a zstd patch over the kept file, a whole file from the delta, or the kept file as it
    /// is; every file's SHA-256 must match the manifest. Files the manifest does not list are not carried over.
    nonisolated private static func assemble(_ m: DeltaManifest, base: URL, delta: URL, into out: URL) throws {
        let fm = FileManager.default
        try? fm.removeItem(at: out)
        try fm.createDirectory(at: out, withIntermediateDirectories: true)
        for d in m.dirs ?? [] where safePath(d) {
            try fm.createDirectory(at: out.appendingPathComponent(d), withIntermediateDirectories: true)
        }
        let modes = m.modes ?? [:]
        for (rel, sha) in m.files {
            try Task.checkCancellation()
            guard safePath(rel) else { throw PatchError.failed("bad path in delta: \(rel)") }
            let dst = out.appendingPathComponent(rel)
            try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
            let patch = delta.appendingPathComponent("patch/\(rel).zst")
            let whole = delta.appendingPathComponent("payload/\(rel)")
            if fm.fileExists(atPath: patch.path) {
                var err = [CChar](repeating: 0, count: 256)
                guard ct_zstd_patch(base.appendingPathComponent(rel).path, patch.path, dst.path, &err, Int32(err.count)) == 0 else {
                    throw PatchError.failed("patch \(rel): \(String(cString: err))")
                }
            } else {
                try fm.copyItem(at: fm.fileExists(atPath: whole.path) ? whole : base.appendingPathComponent(rel), to: dst)
            }
            guard try FileChecks.sha256(of: dst) == sha.lowercased() else {
                throw PatchError.failed("hash mismatch: \(rel)")
            }
            if let m = modes[rel] { try fm.setAttributes([.posixPermissions: m], ofItemAtPath: dst.path) }
        }
    }

    nonisolated private static func safePath(_ rel: String) -> Bool {
        !rel.isEmpty && !rel.hasPrefix("/") && !rel.split(separator: "/").contains("..") && !rel.contains("\0")
    }

    nonisolated private static func safeName(_ name: String) -> Bool {
        name.hasSuffix(".app") && !name.contains("/") && name != ".app"
    }

    private func replaceBase(with app: URL, app name: String, _ r: AppRelease) throws {
        let fm = FileManager.default
        let fresh = dir.appendingPathComponent("base.new", isDirectory: true)
        try? fm.removeItem(at: fresh)
        try fm.createDirectory(at: fresh, withIntermediateDirectories: true)
        try fm.moveItem(at: app, to: fresh.appendingPathComponent(name))
        try? fm.removeItem(at: baseInfoURL)
        if fm.fileExists(atPath: baseDir.path) {
            let old = dir.appendingPathComponent("base.old-\(UUID().uuidString)", isDirectory: true)
            try fm.moveItem(at: baseDir, to: old)
            PatcherModel.discardInBackground(old)
        }
        try fm.moveItem(at: fresh, to: baseDir)
        try JSONEncoder().encode(BaseInfo(app: name, version: r.version, build: r.build)).write(to: baseInfoURL)
    }

    // MARK: Download

    private func download(_ url: URL, to file: URL, size: Int64, sha256: String, delta: Bool) async throws {
        phase = .downloading(received: 0, total: size, delta: delta)
        let headers = await AppFeedAPI.headers(for: url)
        _ = try await Downloader().download(url, to: file, headers: headers) { got, total in
            Task { @MainActor [weak self] in
                guard let self, case .downloading = self.phase else { return }
                self.phase = .downloading(received: got, total: total > 0 ? total : size, delta: delta)
            }
        }
        try Task.checkCancellation()
        let actual = try await Task.detached(priority: .userInitiated) { try FileChecks.sha256(of: file) }.value
        guard actual == sha256.lowercased() else {
            try? FileManager.default.removeItem(at: file)
            throw DownloadError.checksum(expected: sha256, actual: actual)
        }
    }

    // MARK: Install over itms-services

    private func install(_ output: URL, _ r: AppRelease, beta: Bool) async throws {
        try server.start(serving: output) { [weak self] event in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch event {
                case .requested: self.phase = .transferring(sent: 0, total: 0)
                case .progress(let sent, let total): self.phase = .transferring(sent: sent, total: total)
                case .finished:
                    self.phase = .installing
                    Haptics.success()
                    self.record(InstalledApp(version: r.version, build: r.build, beta: beta, date: Date()))
                    self.scheduleStop(after: 90)
                case .interrupted(let sent, let total, let why):
                    BuildLog.add("app install: dropped at \(sent)/\(total): \(why)")
                    self.stopServer()
                    self.fail(T("iOS прервал загрузку на %@ из %@. Если %@ уже стоит с другой подписью, удали его и нажми «Повторить».",
                                Format.bytes(sent), Format.bytes(total), self.title))
                case .failed(let why):
                    self.stopServer()
                    self.fail(why)
                }
            }
        }
        // 1.4.3: the manifest names the port the server took (47555–47574)
        let manifest = ReleaseSource.manifestURL(bundleID: signBundleID.isEmpty ? r.bundleId : signBundleID, title: title, version: r.version, port: server.port, token: server.token)
        // 1.4.21 (review P2): the manifest is read as a plist from the trusted origin, not searched as text
        guard await InstallManifest.check(manifest, bundleID: signBundleID.isEmpty ? r.bundleId : signBundleID,
                                          packageURL: "http://127.0.0.1:\(server.port)\(server.ipaPath)") else {
            stopServer()
            throw PatchError.failed(T("Сервер установки %@ не ответил. Проверь интернет и нажми «Повторить».", ReleaseSource.slug))
        }
        scheduleStop(after: 600)
        phase = .waitingForInstaller
        let link = "itms-services://?action=download-manifest&url="
            + (manifest.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
        guard let url = URL(string: link), await UIApplication.shared.open(url) else {
            stopServer()
            throw PatchError.failed(T("iOS не открыл ссылку установки (itms-services)."))
        }
    }

    private func scheduleStop(after seconds: UInt64) {
        serverStop?.cancel()
        serverStop = Task { [weak self] in
            try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self else { return }
                self.server.stop()
                if self.phase == .waitingForInstaller { self.phase = .idle }
            }
        }
    }

    private func stopServer() {
        serverStop?.cancel()
        server.stop()
    }

    var servingPort: Bool { server.isRunning }

    private func record(_ i: InstalledApp) {
        installed = i
        if let d = try? JSONEncoder().encode(i) { UserDefaults.standard.set(d, forKey: "app.\(id).installed") }
    }

    private func fail(_ message: String) {
        withAnimation(Motion.spatial) { phase = .failed(message) }
        Haptics.error()
    }
}

extension JSONDecoder {
    static let snake: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()
}

/// Apps the store can install, one installer each (kept alive for the whole session).
@MainActor
final class AppCatalog: ObservableObject {
    @Published private(set) var installers: [String: AppInstaller] = [:]
    /// SkyTok's install may hold the 127.0.0.1 port (set once by the root view).
    var claimPort: () -> Bool = { true } { didSet { installers.values.forEach { $0.claimPort = claimPort } } }

    func installer(for p: Product) -> AppInstaller {
        if let i = installers[p.id] { return i }
        let i = AppInstaller(id: p.id, title: p.name)
        i.claimPort = claimPort
        installers[p.id] = i
        return i
    }
}
