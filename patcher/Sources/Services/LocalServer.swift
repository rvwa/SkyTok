// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import Foundation
import Network

/// Minimal HTTP/1.1 file server bound to 127.0.0.1 only. iOS' installer (installd) fetches the
/// signed IPA from here after it reads the HTTPS manifest. Nothing is reachable from the network.
final class LocalServer {
    /// 1.4.3 (owner 05.12: «Локальный сервер не запустился (порт 47555): Address already in use»): SkyStore has two of
    /// these (SkyTok's install and the app store), and a stopped listener frees its port only a moment later. The first
    /// free port of 47555–47574 is taken; the manifest names it (server: install/manifest.plist?port=).
    static let ports: ClosedRange<UInt16> = 47555...47574
    private(set) var port: UInt16 = 47555
    /// 1.4.4 (own audit): a random path per start (the manifest names it, ?t=): while the server runs, another app on
    /// the phone could otherwise fetch the signed IPA (with the user's profile) from the fixed /skytok.ipa.
    private(set) var token = ""
    var ipaPath: String { "/\(token).ipa" }

    enum Event {
        case requested
        case progress(sent: Int64, total: Int64)
        case finished
        /// The installer closed the connection mid-file; it may or may not come back.
        case interrupted(sent: Int64, total: Int64, String)
        case failed(String)
    }

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "patcher.localserver")
    private var file: URL?
    private var fileSize: Int64 = 0
    private var onEvent: ((Event) -> Void)?

    var isRunning: Bool { listener != nil }

    func start(serving file: URL, onEvent: @escaping (Event) -> Void) throws {
        stop()
        guard let free = Self.ports.first(where: Self.isFree) else {
            throw NSError(domain: "LocalServer", code: 48, userInfo: [NSLocalizedDescriptionKey:
                T("Локальный сервер не запустился: порты %@–%@ заняты. Закрой SkyStore из переключателя приложений и открой снова.",
                  String(Self.ports.lowerBound), String(Self.ports.upperBound))])
        }
        port = free
        token = (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
        self.file = file
        self.fileSize = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int64) ?? 0
        self.onEvent = onEvent

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: port)!)
        let l = try NWListener(using: params)
        l.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
        let chosen = port
        l.stateUpdateHandler = { [weak self] state in
            if case .failed(let err) = state {
                self?.onEvent?(.failed(T("Локальный сервер не запустился (порт %@): %@", String(chosen), err.localizedDescription)))
            }
        }
        l.start(queue: queue)
        listener = l
    }

    /// Whether 127.0.0.1:port can be bound right now (a plain socket, closed again at once).
    private static func isFree(_ port: UInt16) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return true }
        defer { close(fd) }
        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        return withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0 }
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    // MARK: - HTTP

    /// 1.4.21 (review P2): a request's header is at most this long and must arrive within headerTimeout, before any parsing.
    private static let headerMax = 16 * 1024
    private static let headerTimeout: Double = 15
    private final class Pending { var done = false }

    private func accept(_ conn: NWConnection) {
        conn.start(queue: queue)
        let pending = Pending()
        queue.asyncAfter(deadline: .now() + Self.headerTimeout) { if !pending.done { pending.done = true; conn.cancel() } }
        readHeader(conn, buffer: Data(), pending: pending)
    }

    private func readHeader(_ conn: NWConnection, buffer: Data, pending: Pending) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: Self.headerMax + 4 - buffer.count) { [weak self] data, _, done, error in
            guard let self, !pending.done else { return }
            var buf = buffer
            if let data { buf.append(data) }
            if let end = buf.range(of: Data("\r\n\r\n".utf8)), end.lowerBound <= Self.headerMax {
                pending.done = true
                self.handle(conn, header: String(decoding: buf[..<end.lowerBound], as: UTF8.self))
            } else if error != nil || done || buf.count >= Self.headerMax + 4 {
                pending.done = true
                conn.cancel()
            } else {
                self.readHeader(conn, buffer: buf, pending: pending)
            }
        }
    }

    /// One valid byte range of a file of `size` bytes: "bytes=a-b", "bytes=a-" or "bytes=-n". nil = not satisfiable.
    static func byteRange(_ spec: String, size: Int64) -> ClosedRange<Int64>? {
        let v = spec.trimmingCharacters(in: .whitespaces)
        guard size > 0, v.lowercased().hasPrefix("bytes="), !v.contains(",") else { return nil }
        let ab = v.dropFirst(6).split(separator: "-", omittingEmptySubsequences: false)
        guard ab.count == 2 else { return nil }
        let a = ab[0].trimmingCharacters(in: .whitespaces), b = ab[1].trimmingCharacters(in: .whitespaces)
        let digits = { (x: String) in !x.isEmpty && x.count <= 18 && x.allSatisfy(\.isASCII) && x.allSatisfy(\.isNumber) }
        if a.isEmpty {
            guard digits(b), let n = Int64(b), n > 0 else { return nil }
            return max(0, size - n)...(size - 1)
        }
        guard digits(a), let start = Int64(a), start < size else { return nil }
        if b.isEmpty { return start...(size - 1) }
        guard digits(b), let end = Int64(b), end >= start else { return nil }
        return start...min(end, size - 1)
    }

    private func handle(_ conn: NWConnection, header: String) {
        let lines = header.components(separatedBy: "\r\n")
        let parts = (lines.first ?? "").split(separator: " ")
        guard parts.count >= 2 else { return respond(conn, status: "400 Bad Request") }
        let method = String(parts[0])
        let path = String(parts[1]).components(separatedBy: "?").first ?? ""
        guard method == "GET" || method == "HEAD" else { return respond(conn, status: "405 Method Not Allowed") }
        guard !token.isEmpty, path == ipaPath, let file, fileSize > 0 else { return respond(conn, status: "404 Not Found") }

        // Optional single range in case installd resumes; 1.4.21 (review P2): anything else is 416, the file is not read.
        var start: Int64 = 0
        var end: Int64 = fileSize - 1
        var partial = false
        let ranges = lines.filter { $0.lowercased().hasPrefix("range:") }
        if !ranges.isEmpty {
            guard ranges.count == 1, let r = Self.byteRange(String(ranges[0].dropFirst(6)), size: fileSize) else {
                let h = "HTTP/1.1 416 Range Not Satisfiable\r\nContent-Range: bytes */\(fileSize)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                conn.send(content: Data(h.utf8), contentContext: .finalMessage, isComplete: true,
                          completion: .contentProcessed { _ in conn.cancel() })
                return
            }
            start = r.lowerBound
            end = r.upperBound
            partial = true
        }
        let length = end - start + 1
        var head = "HTTP/1.1 \(partial ? "206 Partial Content" : "200 OK")\r\n"
        head += "Content-Type: application/octet-stream\r\n"
        head += "Content-Length: \(length)\r\n"
        head += "Accept-Ranges: bytes\r\n"
        if partial { head += "Content-Range: bytes \(start)-\(end)/\(fileSize)\r\n" }
        head += "Connection: close\r\n\r\n"

        if method == "HEAD" {
            conn.send(content: Data(head.utf8), contentContext: .finalMessage, isComplete: true,
                      completion: .contentProcessed { _ in conn.cancel() })
            return
        }
        guard let handle = try? FileHandle(forReadingFrom: file) else {
            return respond(conn, status: "500 Internal Server Error")
        }
        do { try handle.seek(toOffset: UInt64(start)) } catch {
            try? handle.close()
            return respond(conn, status: "500 Internal Server Error")
        }
        onEvent?(.requested)
        conn.send(content: Data(head.utf8), completion: .contentProcessed { [weak self] err in
            if err != nil { try? handle.close(); conn.cancel(); return }
            self?.pump(conn, handle: handle, remaining: length, sent: 0, total: length)
        })
    }

    private func pump(_ conn: NWConnection, handle: FileHandle, remaining: Int64, sent: Int64, total: Int64) {
        if remaining <= 0 {
            try? handle.close()
            conn.send(content: nil, contentContext: .finalMessage, isComplete: true,
                      completion: .contentProcessed { _ in conn.cancel() })
            onEvent?(.finished)
            return
        }
        let n = Int(min(remaining, 1 << 20))
        let chunk = (try? handle.read(upToCount: n)) ?? Data()
        if chunk.isEmpty {
            try? handle.close()
            conn.cancel()
            onEvent?(.failed(T("Файл IPA обрезан при отдаче установщику.")))
            return
        }
        conn.send(content: chunk, completion: .contentProcessed { [weak self] err in
            guard let self else { try? handle.close(); return }
            if let err {
                try? handle.close()
                conn.cancel()
                self.onEvent?(.interrupted(sent: sent, total: total, err.localizedDescription))
                return
            }
            let s = sent + Int64(chunk.count)
            self.onEvent?(.progress(sent: s, total: total))
            self.pump(conn, handle: handle, remaining: remaining - Int64(chunk.count), sent: s, total: total)
        })
    }

    private func respond(_ conn: NWConnection, status: String) {
        let r = "HTTP/1.1 \(status)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        conn.send(content: Data(r.utf8), contentContext: .finalMessage, isComplete: true,
                  completion: .contentProcessed { _ in conn.cancel() })
    }
}
