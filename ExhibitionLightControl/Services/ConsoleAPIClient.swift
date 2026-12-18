import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case unauthorized
    case serverError(String)
    case decodingError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "服务器地址格式无效"
        case .unauthorized: return "需要登录鉴权"
        case .serverError(let msg): return msg
        case .decodingError(let msg): return "数据解析失败：\(msg)"
        }
    }
}

private final class SelfSignedSessionDelegate: NSObject, URLSessionDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

final class ConsoleAPIClient {
    private let delegate = SelfSignedSessionDelegate()
    private lazy var session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.httpCookieAcceptPolicy = .always
        cfg.httpShouldSetCookies = true
        cfg.timeoutIntervalForRequest = requestTimeout
        cfg.timeoutIntervalForResource = max(requestTimeout * 2, 5)
        return URLSession(configuration: cfg, delegate: delegate, delegateQueue: nil)
    }()

    var profile: ServerProfile
    private(set) var authToken: String?
    private let requestTimeout: TimeInterval

    /// requestTimeout 默认 12 秒；冷启动直连探测时传入较短值，快速判定主控机是否在线
    init(profile: ServerProfile, requestTimeout: TimeInterval = 12) {
        self.profile = profile
        self.requestTimeout = requestTimeout
    }

    func clearAuth() {
        authToken = nil
    }

    private func makeURL(path: String, includeToken: Bool = false) throws -> URL {
        var urlStr = profile.baseURLString + path
        if includeToken, let token = authToken, !token.isEmpty {
            let sep = urlStr.contains("?") ? "&" : "?"
            urlStr += "\(sep)token=\(token.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? token)"
        }
        guard let url = URL(string: urlStr) else { throw APIError.invalidURL }
        return url
    }

    func fetchState() async throws -> ConsoleState {
        let url = try makeURL(path: "/api/state", includeToken: true)
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw APIError.serverError("无响应")
        }
        if http.statusCode == 401 { throw APIError.unauthorized }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.serverError("HTTP \(http.statusCode)")
        }
        struct Wrapper: Codable {
            let ok: Bool?
            let state: ConsoleState?
            let error: String?
        }
        let decoded = try JSONDecoder().decode(Wrapper.self, from: data)
        if let state = decoded.state {
            return state
        }
        throw APIError.serverError(decoded.error ?? "未返回有效状态")
    }

    func login(account: String, password: String) async throws {
        let url = try makeURL(path: "/api/login")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "account": account,
            "password": password
        ])

        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw APIError.serverError("无响应")
        }

        // Capture slc_token cookie for WebSocket upgrade query param
        if let setCookie = http.value(forHTTPHeaderField: "Set-Cookie") {
            if let range = setCookie.range(of: #"slc_token=([^;]+)"#, options: .regularExpression) {
                let raw = String(setCookie[range]).replacingOccurrences(of: "slc_token=", with: "")
                self.authToken = raw.removingPercentEncoding ?? raw
            }
        }

        struct Resp: Codable { let ok: Bool?; let error: String? }
        let decoded = try? JSONDecoder().decode(Resp.self, from: data)
        if http.statusCode == 401 {
            throw APIError.serverError(decoded?.error ?? "账号或密码错误")
        }
        guard (200..<300).contains(http.statusCode), decoded?.ok == true else {
            throw APIError.serverError(decoded?.error ?? "登录失败 (HTTP \(http.statusCode))")
        }
    }

    func logout() async {
        guard let url = try? makeURL(path: "/api/logout", includeToken: true) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        _ = try? await session.data(for: req)
        authToken = nil
    }

    @discardableResult
    func sendAction(_ action: String, payload: [String: Any] = [:], timeout: TimeInterval = 15) async throws -> Data {
        let url = try makeURL(path: "/api/action", includeToken: true)
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = timeout
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "action": action,
            "payload": payload
        ])

        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw APIError.serverError("无响应")
        }
        if http.statusCode == 401 { throw APIError.unauthorized }

        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let ok = json["ok"] as? Bool ?? false
            if !ok {
                let err = json["error"] as? String ?? "操作失败 (HTTP \(http.statusCode))"
                throw APIError.serverError(err)
            }
        } else if !(200..<300).contains(http.statusCode) {
            throw APIError.serverError("HTTP \(http.statusCode)")
        }
        return data
    }

    func sendAIChat(messages: [[String: String]]) async throws -> AIChatResponse {
        let data = try await sendAction("aiChat", payload: ["messages": messages], timeout: 60)
        struct Wrapper: Codable {
            let ok: Bool?
            let result: AIChatResponse?
            let error: String?
        }
        let wrapped = try JSONDecoder().decode(Wrapper.self, from: data)
        if let result = wrapped.result {
            return result
        }
        throw APIError.serverError(wrapped.error ?? "AI 未返回有效结果")
    }

    func makeWebSocketTask() throws -> URLSessionWebSocketTask {
        var urlStr = profile.wsURLString
        if let token = authToken, !token.isEmpty {
            urlStr += "?token=\(token.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? token)"
        }
        guard let url = URL(string: urlStr) else { throw APIError.invalidURL }
        return session.webSocketTask(with: url)
    }
}
