// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import Foundation

/// 1.4.29 (owner 23.12: «deb файл должен быть отдельным методом скачивания, ты нажимаешь и выбираешь, куда deb сохранить»):
/// downloads the release's .deb, checks it against the feed's SHA-256 and opens the system save picker. Nothing is
/// installed. The downloaded copy lives as long as the download sheet, so a cancelled picker opens again without a new
/// download.
@MainActor
final class DebDownload: ObservableObject {
    enum State: Equatable {
        case idle
        case downloading(received: Int64, total: Int64)
        case verifying
        case ready            // checked and on disk; the picker is open or was closed without a choice
        case saved(String)    // the folder the user chose
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    private var job: Task<Void, Never>?
    private var file: URL?
    private let dir = FileManager.default.temporaryDirectory.appendingPathComponent("deb-\(UUID().uuidString)", isDirectory: true)

    /// The biggest .deb SkyStore takes (the mod's package is ~10 MB).
    private static let maxSize: Int64 = 256 << 20

    var isBusy: Bool {
        switch state {
        case .downloading, .verifying: return true
        default: return false
        }
    }

    deinit {
        job?.cancel()
        try? FileManager.default.removeItem(at: dir)
    }

    /// The row was tapped: download, or open the picker again for the file already here.
    func tap(_ release: GHRelease, _ asset: GHAsset) {
        guard !isBusy else { return }
        if let file, FileManager.default.fileExists(atPath: file.path) {
            choosePlace(file)
            return
        }
        guard let expected = release.expectedSHA256(of: asset), asset.size > 0, asset.size <= Self.maxSize else {
            fail(T("У этой версии мода нет проверяемой контрольной суммы. Обнови список версий или выбери другую."))
            return
        }
        Haptics.tap()
        state = .downloading(received: 0, total: asset.size)
        let dir = dir
        job = Task { [weak self] in
            do {
                let have = FileChecks.freeSpace()
                // one copy here, one where the user saves it
                if have < asset.size * 2 { throw DownloadError.noSpace(need: asset.size * 2, have: have) }
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let dest = dir.appendingPathComponent(asset.name)
                // Beta files are behind the same access as the beta feed.
                var headers: [String: String] = [:]
                if BetaAccess.isBetaURL(asset.browserDownloadUrl), let t = BetaAccess.credential {
                    headers = await BetaAccess.signedHeaders(t, method: "GET", url: asset.browserDownloadUrl)
                }
                _ = try await Downloader().download(asset.browserDownloadUrl, to: dest, headers: headers) { got, total in
                    Task { @MainActor [weak self] in
                        guard let self, case .downloading = self.state else { return }
                        self.state = .downloading(received: got, total: total > 0 ? total : asset.size)
                    }
                }
                try Task.checkCancellation()
                self?.state = .verifying
                let actual = try await Task.detached(priority: .userInitiated) { try FileChecks.sha256(of: dest) }.value
                try Task.checkCancellation()
                guard actual == expected else {
                    try? FileManager.default.removeItem(at: dest)
                    throw DownloadError.checksum(expected: expected, actual: actual)
                }
                guard let self else { return }
                self.file = dest
                self.choosePlace(dest)
            } catch {
                // cancel() has already put the row back
                if Task.isCancelled || error is CancellationError { return }
                self?.fail(error.localizedDescription)
            }
        }
    }

    func cancel() {
        guard isBusy else { return }
        job?.cancel()
        job = nil
        state = .idle
    }

    private func choosePlace(_ file: URL) {
        Haptics.selection()
        state = .ready
        DocumentPicker.shared.export(file, onPick: { [weak self] dest in
            Task { @MainActor [weak self] in
                self?.state = .saved(dest.deletingLastPathComponent().lastPathComponent)
                Haptics.success()
            }
        }, onCancel: {})
    }

    private func fail(_ why: String) {
        state = .failed(why)
        Haptics.error()
    }
}
