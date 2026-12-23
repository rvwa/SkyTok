// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import CryptoKit
import Foundation

enum DownloadError: LocalizedError {
    case http(Int), checksum(expected: String, actual: String), noSpace(need: Int64, have: Int64)

    var errorDescription: String? {
        switch self {
        case .http(let code):
            return T("Сервер вернул %@ при скачивании файла.", String(code))
        case .checksum:
            return T("Контрольная сумма пакета мода не совпала с релизом — файл повреждён при загрузке. Скачай заново.")
        case .noSpace(let need, let have):
            return T("Мало места: нужно ~%@, свободно %@. Освободи место и повтори.", Format.bytes(need), Format.bytes(have))
        }
    }
}

/// URLSession download with byte progress, async/await and cancellation.
final class Downloader: NSObject, URLSessionDownloadDelegate {
    private var session: URLSession!
    private var continuation: CheckedContinuation<URL, Error>?
    private var destination: URL?
    private var onProgress: ((Int64, Int64) -> Void)?
    private var task: URLSessionDownloadTask?
    private var lastReport: CFAbsoluteTime = 0
    /// 1.4.21 (review P1): a download with secret headers may not be redirected off its own origin.
    private var withSecrets = false

    override init() {
        super.init()
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 60
        cfg.waitsForConnectivity = false
        session = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }

    func download(_ url: URL, to dest: URL, headers: [String: String] = [:],
                  progress: @escaping (Int64, Int64) -> Void) async throws -> URL {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<URL, Error>) in
                self.continuation = c
                self.destination = dest
                self.onProgress = progress
                var req = URLRequest(url: url)
                // 1.4.21 (review P1): secret headers go only to the server's own HTTPS origin
                let send = TrustedOrigin.isTrusted(url) ? headers : [:]
                self.withSecrets = !send.isEmpty
                send.forEach { req.setValue($1, forHTTPHeaderField: $0) }
                let t = self.session.downloadTask(with: req)
                self.task = t
                t.resume()
            }
        } onCancel: { [weak self] in
            self?.task?.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        if withSecrets && !TrustedOrigin.sameOrigin(task.originalRequest?.url, request.url) {
            BuildLog.add("download: redirect to another origin refused (\(request.url?.host ?? "?"))")
            completionHandler(nil)
        } else {
            completionHandler(request)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        // ~10 UI updates per second is plenty; URLSession calls this every few dozen KB.
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastReport >= 0.1 || totalBytesWritten == totalBytesExpectedToWrite else { return }
        lastReport = now
        onProgress?(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let dest = destination else { return }
        if let http = downloadTask.response as? HTTPURLResponse, http.statusCode != 200 {
            finish(.failure(DownloadError.http(http.statusCode)))
            return
        }
        do {
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: location, to: dest)
            finish(.success(dest))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            if (error as NSError).code == NSURLErrorCancelled {
                finish(.failure(CancellationError()))
            } else {
                finish(.failure(error))
            }
        }
    }

    private func finish(_ result: Result<URL, Error>) {
        let c = continuation
        continuation = nil
        task = nil
        c?.resume(with: result)
    }
}

enum FileChecks {
    static func sha256(of url: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: url)
        defer { try? h.close() }
        var hasher = SHA256()
        while true {
            let chunk = try h.read(upToCount: 4 << 20) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// 1.4.11 (owner 07.12: «сделать IPA не получается: ошибка подписи, Info.plist не читается, к хранилищу нет доступа»):
    /// the «important usage» figure counts space iOS could purge later, but a write in the middle of a build gets only the
    /// space free right now; with less, unpacking, signing or saving failed in different places. The smaller one counts.
    static func freeSpace() -> Int64 {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let v = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        let important = v?.volumeAvailableCapacityForImportantUsage ?? Int64.max
        let now = v?.volumeAvailableCapacity.map(Int64.init) ?? Int64.max
        return min(important, now)
    }

    /// Unpacked bundle (~1.7× the zipped TikTok) + re-zipped output (~1.1×, or ~1.7× stored) + headroom.
    static func ensureSpace(forPatching ipaSize: Int64, stored: Bool = false) throws {
        // TikTok 48 unpacks to ~2.8× its IPA; plus the packed result and headroom (1.4.11: was 3.2 / 3.8)
        let need = Int64(Double(ipaSize) * (stored ? 4.6 : 4.0))
        let have = freeSpace()
        if have < need { throw DownloadError.noSpace(need: need, have: have) }
    }
}
