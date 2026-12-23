import CryptoKit
import Foundation
import Security
import UIKit

enum EpguError: LocalizedError {
    case badAnswer(String)
    case httpError(Int, String)
    case missingStudentId
    case notSignedIn

    var errorDescription: String? {
        switch self {
        case .badAnswer(let msg):
            return msg
        case .httpError(let code, let body):
            let reason: String
            switch code {
            case 401, 403, 419, 440:
                reason = "доступ запрещён, сессия истекла"
            case 404:
                reason = "метод не найден — сервер мог измениться"
            case 429:
                reason = "слишком много запросов, попробуй позже"
            case 500...:
                reason = "сервер «Моей школы» временно не отвечает"
            default:
                reason = "сервер отклонил запрос"
            }
            let snippet = body.trimmingCharacters(in: .whitespacesAndNewlines)
            if snippet.isEmpty {
                return "Ошибка: \(reason) (HTTP \(code))"
            }
            return "Ошибка: \(reason) (HTTP \(code)) — \(snippet.prefix(140))"
        case .missingStudentId:
            return "Нет идентификатора ученика — выйди и войди снова"
        case .notSignedIn:
            return "Вход в «Мою школу» не выполнен"
        }
    }
}

struct EpguHTTPResponse {
    let statusCode: Int
    let body: String
    let cookies: [String: String]
}

final class EpguLog {
    static let shared = EpguLog()
    private let lock = NSLock()
    private var entries: [String] = []

    func append(method: String, url: String, status: Int, body: String) {
        let maskedURL = Self.maskQuery(url)
        let maskedBody = Self.maskJSON(String(body.prefix(400)))
        let stamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        let line = "[\(stamp)] \(method) \(maskedURL)\n→ HTTP \(status) \(maskedBody)"
        lock.lock()
        entries.insert(line, at: 0)
        if entries.count > 60 { entries.removeLast(entries.count - 60) }
        lock.unlock()
    }

    func appendNote(_ message: String) {
        let stamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        let line = "[\(stamp)] INFO \(message)"
        lock.lock()
        entries.insert(line, at: 0)
        if entries.count > 60 { entries.removeLast(entries.count - 60) }
        lock.unlock()
    }

    func dump() -> String {
        lock.lock()
        defer { lock.unlock() }
        return entries.joined(separator: "\n\n")
    }

    func clear() {
        lock.lock()
        entries.removeAll()
        lock.unlock()
    }

    private static func maskQuery(_ s: String) -> String {
        s.replacingOccurrences(
            of: #"(?i)((?:token|code|fat_code|client_secret|code_verifier|state|instanceId)=)[^&]+"#,
            with: "$1***",
            options: .regularExpression
        )
    }

    private static func maskJSON(_ s: String) -> String {
        s.replacingOccurrences(
            of: #"(?i)(\"(?:access_?token|refresh_?token|id_token|sessionId|secret|entToken|token|sp_session|acc_t|student_last_name|student_first_name|student_middle_name|student_birth_date|student_id|mdm_id)\"\s*:\s*\")[^\"]+"#,
            with: "$1***",
            options: .regularExpression
        )
    }
}

/// Exact port of `Epgu.java` OAuth2 PKCE + `auth-provider/mobile` handshake.
enum EpguAuth {
    static let baseURL = "https://www.gosuslugi.ru/"
    static let esiaURL = "https://esia.gosuslugi.ru/aas/oauth2/"
    static let clientId = "PGU"
    static let redirectURI = "gosuslugi-school://delegatedauth"
    static let tokenRedirectURI = "https://www.gosuslugi.ru/tut-nichego-net"
    static let scope = "http://esia.gosuslugi.ru/usr_inf?mode=w http://esia.gosuslugi.ru/usr_sec?mode=w"
    static let userAgent = "mp_gosuslugi_android_school/5.3.0.486"

    private static let noRedirectSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 25
        cfg.timeoutIntervalForResource = 45
        cfg.httpCookieAcceptPolicy = .never
        cfg.httpShouldSetCookies = false
        return URLSession(configuration: cfg, delegate: NoRedirectDelegate.shared, delegateQueue: nil)
    }()

    static var deviceModel: String {
        var sysInfo = utsname()
        uname(&sysInfo)
        let machine = withUnsafePointer(to: &sysInfo.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        return machine.isEmpty ? "iPhone" : machine
    }

    static func formEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    static func buildEntToken(deviceId: String) -> String {
        let payload: [String: Any] = [
            "persistent": ["device_id": deviceId],
            "rnd_id": UUID().uuidString,
            "app_name": "MP_SCHOOL",
            "phone_model": deviceModel,
            "os_type": "android",
            "os_version": "14",
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else {
            return ""
        }
        return data.base64EncodedString()
    }

    static func generateVerifier() -> String {
        let chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        var bytes = [UInt8](repeating: 0, count: 43)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return String(bytes.map { chars[Int($0) % chars.count] })
    }

    static func pkceChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func decodeJWTPayload(_ jwt: String) -> [String: Any]? {
        let parts = jwt.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var b64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64.append("=") }
        guard let data = Data(base64Encoded: b64) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func http(
        method: String,
        urlString: String,
        body: String? = nil,
        contentType: String? = "application/json",
        cookie: String? = nil
    ) async throws -> EpguHTTPResponse {
        guard let url = URL(string: urlString) else {
            throw EpguError.badAnswer("Неверный адрес сервера: \(urlString)")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let cookie = cookie, !cookie.isEmpty {
            request.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        if let body = body {
            request.httpBody = Data(body.utf8)
            if let ct = contentType {
                request.setValue(ct, forHTTPHeaderField: "Content-Type")
            }
        }

        let (data, response) = try await noRedirectSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw EpguError.badAnswer("Пустой ответ от сервера")
        }
        let bodyText = String(data: data, encoding: .utf8) ?? ""
        var cookies: [String: String] = [:]
        for (rawKey, rawVal) in http.allHeaderFields {
            guard String(describing: rawKey).lowercased() == "set-cookie" else { continue }
            let header = String(describing: rawVal)
            for chunk in header.components(separatedBy: ",") {
                let firstPart = chunk.split(separator: ";", maxSplits: 1).first.map(String.init) ?? ""
                if let eq = firstPart.firstIndex(of: "=") {
                    let name = firstPart[..<eq].trimmingCharacters(in: .whitespaces)
                    let value = firstPart[firstPart.index(after: eq)...].trimmingCharacters(in: .whitespaces)
                    if !name.isEmpty { cookies[name] = value }
                }
            }
        }
        EpguLog.shared.append(method: method, url: urlString, status: http.statusCode, body: bodyText)
        let isAuthStep = urlString.contains("/sign")
            || urlString.contains("saveToken")
            || urlString.contains("createSession")
            || urlString.hasSuffix("/te")
        if isAuthStep && !(200..<300).contains(http.statusCode) {
            throw EpguError.httpError(http.statusCode, bodyText)
        }
        return EpguHTTPResponse(statusCode: http.statusCode, body: bodyText, cookies: cookies)
    }

    /// Step 1: Ping + mobile/sign + build PKCE OAuth2 URL for WKWebView.
    static func begin() async throws -> PendingEpguAuth {
        let deviceId = UUID().uuidString
        let ent = buildEntToken(deviceId: deviceId)

        // Best-effort device registration ping
        let pingURL = "https://esia.gosuslugi.ru/esia-rs/api/public/v1/trm/ping?deviceId=\(formEncode(ent))"
        _ = try? await http(method: "GET", urlString: pingURL, body: nil, contentType: nil, cookie: nil)

        let signBodyData = try JSONSerialization.data(withJSONObject: [
            "scope": scope,
            "client_id": clientId,
        ])
        let signBody = String(data: signBodyData, encoding: .utf8) ?? "{}"
        let signResp = try await http(
            method: "POST",
            urlString: baseURL + "auth-provider/mobile/sign",
            body: signBody,
            contentType: "application/json",
            cookie: nil
        )
        guard let signJSON = (try? JSONSerialization.jsonObject(with: Data(signResp.body.utf8))) as? [String: Any] else {
            throw EpguError.badAnswer("Госуслуги не вернули JSON для входа (auth-provider/mobile/sign)")
        }
        let secret = (signJSON["secret"] as? String) ?? ""
        let timestamp = (signJSON["time"] as? String) ?? ""
        let stateMarker = (signJSON["stateMarker"] as? String) ?? ""
        guard !secret.isEmpty, !timestamp.isEmpty else {
            throw EpguError.badAnswer("Госуслуги не выдали подпись для входа (auth-provider/mobile/sign)")
        }

        let verifier = generateVerifier()
        let challenge = pkceChallenge(for: verifier)
        let encodedScope = scope.replacingOccurrences(of: " ", with: "%20")
        let encodedTimestamp = timestamp
            .replacingOccurrences(of: "+", with: "%2B")
            .replacingOccurrences(of: " ", with: "+")

        let authURL = esiaURL + "fc?client_id=\(clientId)"
            + "&client_secret=\(formEncode(secret))"
            + "&redirect_uri=\(formEncode(redirectURI))"
            + "&scope=\(encodedScope)"
            + "&response_type=fat_code"
            + "&state=\(formEncode(stateMarker))"
            + "&timestamp=\(encodedTimestamp)"
            + "&code_challenge=\(formEncode(challenge))"
            + "&code_challenge_method=S256"
            + "&instanceId=\(formEncode(ent))"

        return PendingEpguAuth(
            deviceId: deviceId,
            entToken: ent,
            secret: secret,
            timestamp: timestamp,
            state: stateMarker,
            codeVerifier: verifier,
            authURL: authURL
        )
    }

    /// Step 2: Exchange redirected `gosuslugi-school://delegatedauth?fat_code=...` for ESIA tokens and Gosuslugi session.
    static func finish(pending: PendingEpguAuth, callbackURL: URL) async throws -> EpguSession {
        let items = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let query = Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })

        if let err = query["error"], !err.isEmpty {
            let desc = query["error_description"] ?? ""
            throw EpguError.badAnswer("ЕСИА отказала во входе: \(err)" + (desc.isEmpty ? "" : " (\(desc))"))
        }

        let fatCode = (query["fat_code"].flatMap { $0.isEmpty ? nil : $0 }) ?? query["code"] ?? ""
        guard !fatCode.isEmpty else {
            throw EpguError.badAnswer("В ответе Госуслуг нет кода входа (fat_code)")
        }
        let state = (query["state"].flatMap { $0.isEmpty ? nil : $0 }) ?? pending.state

        let form = [
            "client_id=\(clientId)",
            "client_secret=\(formEncode(pending.secret))",
            "scope=\(formEncode(scope))",
            "state=\(formEncode(state))",
            "timestamp=\(formEncode(pending.timestamp))",
            "instanceId=\(formEncode(pending.entToken))",
            "redirect_uri=\(formEncode(tokenRedirectURI))",
            "fat_code=\(formEncode(fatCode))",
            "grant_type=fat_code",
            "token_type=Bearer",
            "terminal_name=\(formEncode(deviceModel))",
            "terminal_type=Android",
            "code_verifier=\(formEncode(pending.codeVerifier))",
        ].joined(separator: "&")

        let tokenResp = try await http(
            method: "POST",
            urlString: esiaURL + "te",
            body: form,
            contentType: "application/x-www-form-urlencoded",
            cookie: nil
        )
        guard let tokenJSON = (try? JSONSerialization.jsonObject(with: Data(tokenResp.body.utf8))) as? [String: Any] else {
            throw EpguError.badAnswer("ЕСИА вернула некорректный ответ при обмене кода")
        }

        var session = EpguSession(
            deviceId: pending.deviceId,
            entToken: pending.entToken,
            secret: pending.secret,
            timestamp: pending.timestamp,
            state: state,
            userId: "",
            sessionId: "",
            accessToken: "",
            refreshToken: ""
        )
        try await saveTokens(into: &session, tokenJSON: tokenJSON, fallbackRefresh: nil)
        return session
    }

    static func saveTokens(
        into session: inout EpguSession,
        tokenJSON: [String: Any],
        fallbackRefresh: String?
    ) async throws {
        let accessToken = (tokenJSON["access_token"] as? String) ?? ""
        guard !accessToken.isEmpty else {
            throw EpguError.badAnswer("ЕСИА не вернула токен доступа")
        }
        var refreshToken = (tokenJSON["refresh_token"] as? String) ?? ""
        if refreshToken.isEmpty, let fb = fallbackRefresh {
            refreshToken = fb
        }

        var userId = (tokenJSON["oid"] as? String) ?? ""
        if userId.isEmpty, let n = tokenJSON["oid"] as? NSNumber {
            userId = n.stringValue
        }
        if userId.isEmpty, let jwt = decodeJWTPayload(accessToken) {
            userId = (jwt["urn:esia:sbj_id"] as? String)
                ?? (jwt["urn:esia:sbj_id"] as? NSNumber)?.stringValue
                ?? (jwt["sub"] as? String)
                ?? ""
        }
        if userId.isEmpty {
            userId = session.userId
        }

        let expiresIn = (tokenJSON["expires_in"] as? NSNumber)?.int64Value ?? 3600
        let saveBodyObj: [String: Any] = [
            "id": session.deviceId,
            "userId": userId,
            "name": deviceModel,
            "expires": expiresIn,
            "accessToken": accessToken,
            "type": "Android",
            "refreshToken": refreshToken,
            "entToken": session.entToken,
        ]
        let saveBody = String(data: try JSONSerialization.data(withJSONObject: saveBodyObj), encoding: .utf8) ?? "{}"
        let resp = try await http(
            method: "POST",
            urlString: baseURL + "auth-provider/mobile/saveToken",
            body: saveBody,
            contentType: "application/json",
            cookie: nil
        )
        guard let saveJSON = (try? JSONSerialization.jsonObject(with: Data(resp.body.utf8))) as? [String: Any] else {
            throw EpguError.badAnswer("Госуслуги не создали сессию (некорректный JSON)")
        }
        let sessionId = (saveJSON["sessionId"] as? String) ?? ""
        guard !sessionId.isEmpty else {
            throw EpguError.badAnswer("Госуслуги не создали сессию (saveToken без sessionId)")
        }
        let finalAccess = (saveJSON["accessToken"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? accessToken
        session.userId = userId
        session.sessionId = sessionId
        session.accessToken = finalAccess
        session.refreshToken = refreshToken
    }

    static func refreshSession(_ session: inout EpguSession) async -> Bool {
        // 1. Try createSession first
        do {
            let bodyObj: [String: Any] = [
                "userId": session.userId,
                "accessToken": session.accessToken,
                "entToken": session.entToken,
                "id": session.deviceId,
                "name": deviceModel,
                "type": "Android",
            ]
            let body = String(data: try JSONSerialization.data(withJSONObject: bodyObj), encoding: .utf8) ?? "{}"
            let resp = try await http(
                method: "POST",
                urlString: baseURL + "auth-provider/mobile/v2/createSession",
                body: body,
                contentType: "application/json",
                cookie: nil
            )
            if let json = (try? JSONSerialization.jsonObject(with: Data(resp.body.utf8))) as? [String: Any],
               let newSp = json["sessionId"] as? String, !newSp.isEmpty {
                session.sessionId = newSp
                if let newAcc = json["accessToken"] as? String, !newAcc.isEmpty {
                    session.accessToken = newAcc
                }
                return true
            }
        } catch {
            // Fall through to refresh_token grant
        }

        // 2. Fallback to OAuth2 refresh_token
        guard !session.refreshToken.isEmpty else { return false }
        do {
            let form = [
                "client_id=\(clientId)",
                "client_secret=\(formEncode(session.secret))",
                "scope=\(formEncode(scope))",
                "state=\(formEncode(session.state.isEmpty ? UUID().uuidString : session.state))",
                "timestamp=\(formEncode(session.timestamp))",
                "instanceId=\(formEncode(session.entToken))",
                "redirect_uri=\(formEncode(tokenRedirectURI))",
                "grant_type=refresh_token",
                "refresh_token=\(formEncode(session.refreshToken))",
                "token_type=Bearer",
            ].joined(separator: "&")
            let resp = try await http(
                method: "POST",
                urlString: esiaURL + "te",
                body: form,
                contentType: "application/x-www-form-urlencoded",
                cookie: nil
            )
            guard let json = (try? JSONSerialization.jsonObject(with: Data(resp.body.utf8))) as? [String: Any] else {
                return false
            }
            let existingRefresh = session.refreshToken
            try await saveTokens(into: &session, tokenJSON: json, fallbackRefresh: existingRefresh)
            return true
        } catch {
            return false
        }
    }
}

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    static let shared = NoRedirectDelegate()

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        RussianTrustManager.evaluate(challenge: challenge, completionHandler: completionHandler)
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        RussianTrustManager.evaluate(challenge: challenge, completionHandler: completionHandler)
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
