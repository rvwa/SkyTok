// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import Foundation
import UIKit

// 1.4.19 (owner 15.12: «если в патчере привязан сертификат, ты можешь оттуда прямо его обновить не скачивая файл патчера
// новый, он сам себя обновляет»): with a certificate in SkyStore, a new SkyStore is downloaded, signed with that certificate
// under this app's own bundle ID and installed over itself (itms-services from the local server, as the mod is).
// iOS puts an app over the installed one only from the same team, so it is offered only when this SkyStore was signed
// by the certificate's team and the profile fits its bundle ID; otherwise the banner still links the IPA.
@MainActor
final class SelfUpdater: ObservableObject {
    enum Phase: Equatable {
        case idle
        case downloading(received: Int64, total: Int64)
        case signing
        case waitingForInstaller
        case failed(String)

        var isBusy: Bool {
            switch self {
            case .downloading, .signing: return true
            default: return false
            }
        }
    }

    static let shared = SelfUpdater()   // one state for every banner that shows it
    @Published private(set) var phase: Phase = .idle
    private let server = LocalServer()
    private var job: Task<Void, Never>?
    private var running = false   // a cancelled try may still be signing: the next one waits for it to end
    private var serverStop: Task<Void, Never>?
    private var bgTask: UIBackgroundTaskIdentifier = .invalid
    private let work = FileManager.default.temporaryDirectory.appendingPathComponent("selfupdate", isDirectory: true)

    static var myBundleID: String { Bundle.main.bundleIdentifier ?? "" }

    /// The team that signed this running SkyStore (its embedded profile); nil when installed without one (TrollStore).
    static let myTeamID: String? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url), let info = try? ProvisionInfo.parse(data) else { return nil }
        return info.teamID
    }()

    /// Why this SkyStore can't update itself with `identity` (nil = it can).
    static func blocker(_ identity: SigningIdentity?) -> String? {
        guard let identity else { return T("Сертификат не добавлен.") }
        if identity.isExpired { return T("Сертификат истёк.") }
        guard let team = myTeamID, team == identity.provision.teamID else {
            return T("SkyStore подписан другой командой: поверх него эта подпись не встанет.")
        }
        if !identity.provision.allows(bundleID: myBundleID) {
            return T("Профиль не подходит к %@.", myBundleID)
        }
        return nil
    }

    func start(_ release: GHRelease) {
        guard !phase.isBusy, !running else { return }
        guard let asset = release.patcherIPA, let sha = release.expectedSHA256(of: asset) else {
            return fail(T("В релизе нет файла SkyStore."))
        }
        Haptics.tap()
        BuildLog.begin("self update to \(release.patcherVersion ?? "?")")
        job = Task { [weak self] in await self?.run(asset: asset, sha: sha, version: release.patcherVersion ?? release.version) }
    }

    func dismiss() {
        if !phase.isBusy { phase = .idle }
    }

    /// 1.4.22 (owner 18.12: «отмена, повтор»): stops the download or the signing; the files of this try are removed.
    func cancel() {
        guard phase.isBusy || phase == .waitingForInstaller else { return }
        BuildLog.add("self update cancelled")
        job?.cancel()
        job = nil
        stopServer()
        try? FileManager.default.removeItem(at: work)
        phase = .idle
    }

    private func run(asset: GHAsset, sha: String, version: String) async {
        running = true
        defer { running = false }
        let fm = FileManager.default
        // kept until the local server stops: iOS fetches the IPA from it while SkyStore is in the background
        beginBackground()
        try? fm.removeItem(at: work)
        do {
            try fm.createDirectory(at: work, withIntermediateDirectories: true)
            try FileChecks.ensureSpace(forPatching: asset.size, stored: true)
            // 1. the new SkyStore, checked against the release's SHA-256
            let ipa = work.appendingPathComponent("new.ipa")
            phase = .downloading(received: 0, total: asset.size)
            _ = try await Downloader().download(asset.browserDownloadUrl, to: ipa) { got, total in
                Task { @MainActor [weak self] in
                    guard let self, case .downloading = self.phase else { return }
                    self.phase = .downloading(received: got, total: total > 0 ? total : asset.size)
                }
            }
            try Task.checkCancellation()
            let actual = try await Task.detached(priority: .userInitiated) { try FileChecks.sha256(of: ipa) }.value
            guard actual == sha.lowercased() else { throw DownloadError.checksum(expected: sha, actual: actual) }

            // 2. signed with the certificate under this app's own bundle ID (so it replaces this app, data kept)
            phase = .signing
            let root = work.appendingPathComponent("sign", isDirectory: true)
            try await Task.detached(priority: .userInitiated) { try IPAPatcher.unzip(ipa, to: root) }.value
            try? fm.removeItem(at: ipa)
            let output = work.appendingPathComponent("SkyStore-\(version).ipa")
            let creds = try CertificateStore.materialize()
            defer { creds.wipe() }
            try await IPAPatcher.signApp(folder: root, output: output, credentials: creds, bundleID: Self.myBundleID,
                                         zipLevel: 0, onStage: { _ in }, onProgress: { _ in })
            creds.wipe()
            PatcherModel.discardInBackground(root)
            try Task.checkCancellation()

            // 3. installed over itself from the local server
            try await install(output, version: version)
        } catch where error is CancellationError || Task.isCancelled || (error as? URLError)?.code == .cancelled {
            stopServer()
            phase = .idle
        } catch {
            BuildLog.add("self update failed: \(error.localizedDescription)")
            stopServer()
            fail(error.localizedDescription)
        }
    }

    private func install(_ output: URL, version: String) async throws {
        try server.start(serving: output) { [weak self] event in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch event {
                case .finished:
                    BuildLog.add("self update: iOS took the IPA")
                    self.scheduleStop(after: 90)
                case .interrupted(let sent, let total, let why):
                    BuildLog.add("self update: dropped at \(sent)/\(total): \(why)")
                    self.stopServer()
                    self.fail(T("iOS прервал загрузку на %@ из %@. Нажми «Повторить».", Format.bytes(sent), Format.bytes(total)))
                case .failed(let why):
                    self.stopServer()
                    self.fail(why)
                default: break
                }
            }
        }
        let id = Self.myBundleID
        let manifest = ReleaseSource.manifestURL(bundleID: id, title: "SkyStore", version: version, port: server.port, token: server.token)
        // 1.4.21 (review P2): the manifest is read as a plist from the trusted origin, not searched as text
        guard await InstallManifest.check(manifest, bundleID: id, packageURL: "http://127.0.0.1:\(server.port)\(server.ipaPath)") else {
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
            await MainActor.run { self?.stopServer() }
        }
    }

    private func stopServer() {
        serverStop?.cancel()
        server.stop()
        endBackground()
        if phase == .waitingForInstaller { phase = .idle }
    }

    private func beginBackground() {
        guard bgTask == .invalid else { return }
        bgTask = UIApplication.shared.beginBackgroundTask(withName: "SkyStore self update") { [weak self] in self?.endBackground() }
    }

    private func endBackground() {
        guard bgTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(bgTask)
        bgTask = .invalid
    }

    private func fail(_ message: String) {
        phase = .failed(message)
        Haptics.error()
    }
}
