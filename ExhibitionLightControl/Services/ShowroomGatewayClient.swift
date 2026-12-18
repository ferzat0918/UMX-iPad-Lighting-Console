import Foundation

/// Real-time showroom snapshot streamed from `umx-showroom-bridge` (`GET /events` SSE).
struct GatewayState: Decodable, Equatable {
    struct Madrix: Decodable, Equatable {
        var connected: Bool?
        var blackout: Bool?
        var master: Int?
        var srgbw: [Int]?
        var preset: String?
        var speed: Double?
    }

    struct Arena: Decodable, Equatable {
        var connected: Bool?
        var tinted: Bool?
        var rgb: [Int]?
        var strength: Int?
        var activeL1Clip: Int?
        var activeL2Clip: Int?
        var colorHex: String?
    }

    struct Titan: Decodable, Equatable {
        var connected: Bool?
        var writeOk: Bool?
        var screenSwitchOn: Bool?
        var cueList80Active: Bool?
        var activeUns: [Int]?
        var activeFogLevel: Int?
        var fogAutoOffSeconds: Int?
        var fogShutoffAt: Double?
        var lastColors: [String: [Int]]?
    }

    struct OpeningShow: Decodable, Equatable {
        var connected: Bool?
        var playing: Bool?
        var position: Double?
        var duration: Double?
    }

    struct Outlet: Decodable, Equatable {
        var on: Bool?
        var target: String?
        var mode: String?
        var brightness: Int?
        var rgb: [Int]?
        var fxDmx: Int?
        var speedPct: Int?
        var syncWithHall: Bool?
    }

    var madrix: Madrix?
    var arena: Arena?
    var titan: Titan?
    var openingShow: OpeningShow?
    var ai: GatewayAIState?
    var schedules: GatewaySchedulesState?
    var outlet: Outlet?
}

struct GatewayScheduleItem: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var kind: String // "delay" | "at" | "cron"
    var cron: String?
    var cronHuman: String?
    var nextRunMs: Double
    var nextRunText: String
    var enabled: Bool?
    var actionSummary: String
    var lastRunText: String?
    var lastOk: Bool?

    var isCron: Bool { kind == "cron" }
    var isEnabled: Bool { enabled != false }
}

struct GatewayScheduleHistoryItem: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var kind: String
    var executedAtMs: Double
    var executedAtText: String
    var ok: Bool?
    var detail: String?
}

struct GatewaySchedulesState: Codable, Equatable {
    var items: [GatewayScheduleItem]?
    var history: [GatewayScheduleHistoryItem]?
}

struct GatewayAIModelOption: Codable, Equatable, Identifiable {
    var id: String
    var label: String
}

struct GatewayAIState: Codable, Equatable {
    var enabled: Bool?
    var configured: Bool?
    var model: String?
    var availableModels: [GatewayAIModelOption]?
}

/// Lightweight client for the configured `umx-showroom-bridge` endpoint.
final class ShowroomGatewayClient {
    let baseURL: URL

    init(baseURL: URL) {
        self.baseURL = baseURL
    }

    private func endpointURL(_ path: String) -> URL {
        let baseStr = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let cleanPath = path.hasPrefix("/") ? path : "/\(path)"
        return URL(string: "\(baseStr)\(cleanPath)") ?? baseURL.appendingPathComponent(path)
    }

    func post(_ path: String, _ body: [String: Any]) async throws {
        var req = URLRequest(url: endpointURL(path))
        req.httpMethod = "POST"
        req.timeoutInterval = 4.0
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw NSError(domain: "ShowroomGateway", code: -1, userInfo: [NSLocalizedDescriptionKey: "网关响应无效"])
        }
        guard (200..<300).contains(http.statusCode) else {
            var message = "网关 HTTP \(http.statusCode)"
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let errStr = obj["error"] as? String, !errStr.isEmpty {
                message = errStr
            }
            throw NSError(domain: "ShowroomGateway", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: message])
        }
    }

    func fetchAIConfig() async throws -> GatewayAIState {
        var req = URLRequest(url: endpointURL("/ai/config"))
        req.httpMethod = "GET"
        req.timeoutInterval = 4.0
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
            throw NSError(domain: "ShowroomGateway", code: code, userInfo: [NSLocalizedDescriptionKey: "AI 配置读取失败 (HTTP \(code))"])
        }
        return try JSONDecoder().decode(GatewayAIState.self, from: data)
    }

    func sendAIChat(messages: [[String: String]], model: String?) async throws -> AIChatResponse {
        var req = URLRequest(url: endpointURL("/ai/chat"))
        req.httpMethod = "POST"
        req.timeoutInterval = 45.0
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = ["messages": messages]
        if let model, !model.isEmpty {
            payload["model"] = model
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw NSError(domain: "ShowroomGateway", code: -1, userInfo: [NSLocalizedDescriptionKey: "AI 网关无响应"])
        }
        guard (200..<300).contains(http.statusCode) else {
            var message = "AI 网关 HTTP \(http.statusCode)"
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let errStr = obj["error"] as? String, !errStr.isEmpty {
                message = errStr
            }
            throw NSError(domain: "ShowroomGateway", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: message])
        }
        let decoded = try JSONDecoder().decode(AIChatResponse.self, from: data)
        if decoded.ok == false {
            throw NSError(domain: "ShowroomGateway", code: 500, userInfo: [NSLocalizedDescriptionKey: decoded.reply ?? "AI 执行失败"])
        }
        return decoded
    }

    func events() -> AsyncThrowingStream<GatewayState, Error> {
        let url = endpointURL("/events")
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var req = URLRequest(url: url)
                    req.timeoutInterval = 60.0
                    req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                    let (bytes, resp) = try await URLSession.shared.bytes(for: req)
                    guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                        let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
                        throw NSError(domain: "ShowroomGateway", code: code, userInfo: [NSLocalizedDescriptionKey: "网关 SSE HTTP \(code)"])
                    }
                    let decoder = JSONDecoder()
                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        guard line.hasPrefix("data: ") else { continue }
                        let jsonStr = String(line.dropFirst(6))
                        if let data = jsonStr.data(using: .utf8),
                           let state = try? decoder.decode(GatewayState.self, from: data) {
                            continuation.yield(state)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}
