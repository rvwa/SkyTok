// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import CryptoKit
import Foundation
import Security

// 1.4.21 (security review 16.12, P1/P2 SkyStore): what SkyStore sends with a secret (the account session, the beta signature,
// the owner's token) goes only to the server's own HTTPS origin, and a redirect never carries it anywhere else.

enum TrustedOrigin {
    /// scheme + host + port of ReleaseSource.base (always https: ReleaseSource refuses anything else).
    static var origin: (host: String, port: Int) {
        let u = URL(string: ReleaseSource.base)
        return ((u?.host ?? "skytok.site").lowercased(), u?.port ?? 443)
    }

    /// The exact own origin: https, same host and port, no user or password in the URL.
    static func isTrusted(_ url: URL?) -> Bool {
        guard let url, url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
              let host = url.host?.lowercased() else { return false }
        let o = origin
        return host == o.host && (url.port ?? 443) == o.port
    }

    static func sameOrigin(_ a: URL?, _ b: URL?) -> Bool {
        guard let a, let b, a.scheme?.lowercased() == b.scheme?.lowercased(), a.host?.lowercased() == b.host?.lowercased()
        else { return false }
        let pa = a.port ?? (a.scheme?.lowercased() == "https" ? 443 : 80)
        let pb = b.port ?? (b.scheme?.lowercased() == "https" ? 443 : 80)
        return pa == pb
    }
}

/// Follows a redirect only inside the origin the request started at; anything else stops with the 3xx response.
final class SameOriginRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        let from = task.originalRequest?.url
        if TrustedOrigin.sameOrigin(from, request.url) {
            completionHandler(request)
        } else {
            BuildLog.add("http: redirect to another origin refused (\(request.url?.host ?? "?"))")
            completionHandler(nil)
        }
    }
}

enum SecureHTTP {
    /// For every request that carries a secret, and for the install manifest check.
    static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 60
        cfg.httpCookieAcceptPolicy = .never
        cfg.httpShouldSetCookies = false
        cfg.urlCache = nil
        return URLSession(configuration: cfg, delegate: SameOriginRedirects(), delegateQueue: nil)
    }()

    enum Refused: LocalizedError {
        case untrusted(String)
        var errorDescription: String? {
            switch self {
            case .untrusted(let host): return T("Запрос к %@ не отправлен: это не сервер SkyStore.", host)
            }
        }
    }

    /// The request goes only to the trusted origin; a redirect may not leave it.
    static func data(for req: URLRequest) async throws -> (Data, URLResponse) {
        guard TrustedOrigin.isTrusted(req.url) else { throw Refused.untrusted(req.url?.host ?? "?") }
        return try await session.data(for: req)
    }

    static func upload(for req: URLRequest, from body: Data) async throws -> (Data, URLResponse) {
        guard TrustedOrigin.isTrusted(req.url) else { throw Refused.untrusted(req.url?.host ?? "?") }
        return try await session.upload(for: req, from: body)
    }
}

/// The server's response signature v2 (server/vps/response-signing.mjs): ECDSA P-256 over
/// JSON ["skytok-response-v2", kid, method, path, status, iat, exp] + "\n" + body. The key is the one the mod checks
/// (/etc/skytok/response-sign.pem). The time window is not enforced: a phone with a wrong clock must still update.
enum ResponseSignature {
    private static let publicKey = "BFRMEHhaFVIkAPaVpwK1s/llZqhr5vgdUQhvxWTsugfG1weJgQJVj/PTkmIW92dWSvkpQpZa85P3Do9ZuHjDfLY="
    static let keyID = "4e604e6827e1b00b0478737b"

    private static let key: SecKey? = {
        guard let raw = Data(base64Encoded: publicKey) else { return nil }
        let attrs: [String: Any] = [kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
                                    kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
                                    kSecAttrKeySizeInBits as String: 256]
        return SecKeyCreateWithData(raw as CFData, attrs as CFDictionary, nil)
    }()

    static func verify(_ body: Data, _ response: URLResponse?, method: String = "GET", path: String) -> Bool {
        guard let http = response as? HTTPURLResponse, let key,
              http.value(forHTTPHeaderField: "x-skytok-sig-v2-kid") == keyID,
              let sigB64 = http.value(forHTTPHeaderField: "x-skytok-sig-v2"), let sig = Data(base64Encoded: sigB64),
              let iat = http.value(forHTTPHeaderField: "x-skytok-sig-v2-iat").flatMap(Int.init),
              let exp = http.value(forHTTPHeaderField: "x-skytok-sig-v2-exp").flatMap(Int.init),
              path.allSatisfy({ $0.isASCII && $0 != "\"" && $0 != "\\" }) else { return false }
        let context = "[\"skytok-response-v2\",\"\(keyID)\",\"\(method.uppercased())\",\"\(path)\",\(http.statusCode),\(iat),\(exp)]\n"
        let message = Data(context.utf8) + body
        let ok = SecKeyVerifySignature(key, .ecdsaSignatureMessageX962SHA256, message as CFData, sig as CFData, nil)
        if !ok { BuildLog.add("signature: \(path) did not verify") }
        return ok
    }
}

/// 1.4.21 (review P2): the itms-services manifest is read as a plist, not searched as text. It must come from the trusted
/// origin with no redirect and hold exactly one item: one software-package at our own loopback address, the bundle id
/// and version this install is for.
enum InstallManifest {
    static func check(_ url: URL, bundleID: String, packageURL: String) async -> Bool {
        // the version is the one this SkyStore put into the manifest's address (ReleaseSource.manifestURL)
        let version = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
            .first(where: { $0.name == "version" })?.value ?? ""
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 20
        guard let (data, resp) = try? await SecureHTTP.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              data.count <= 64 * 1024,
              let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let items = root["items"] as? [[String: Any]], items.count == 1,
              let assets = items[0]["assets"] as? [[String: Any]],
              let meta = items[0]["metadata"] as? [String: Any] else {
            BuildLog.add("install: manifest missing or not a plist")
            return false
        }
        let packages = assets.filter { ($0["kind"] as? String) == "software-package" }
        guard packages.count == 1, (packages[0]["url"] as? String) == packageURL,
              (meta["bundle-identifier"] as? String) == bundleID,
              (meta["kind"] as? String) == "software",
              version.isEmpty || (meta["bundle-version"] as? String) == version else {
            BuildLog.add("install: manifest does not match this install")
            return false
        }
        return true
    }
}
