import Foundation
import SwiftUI
import Darwin

// MARK: - Home Assistant Models

struct DiscoveredHomeAssistant: Identifiable, Equatable {
    var id: String { "\(host):\(port)" }
    let host: String
    let port: Int
    let latencyMs: Int
    let providerName: String

    var baseURL: String {
        port == 80 ? "http://\(host)" : "http://\(host):\(port)"
    }
}

enum HABlindSide: String, CaseIterable, Identifiable {
    case left = "左"
    case right = "右"

    var id: String { rawValue }
    var title: String { self == .left ? "左侧窗帘" : "右侧窗帘" }
    var shortTitle: String { self == .left ? "左侧" : "右侧" }
}

enum HABlindLayer: String, CaseIterable, Identifiable {
    case day = "日帘"
    case night = "夜帘"

    var id: String { rawValue }
}

struct HABlindMotor: Equatable {
    var entityId: String
    var state: String          // "open", "closed", "opening", "closing", "unavailable"
    var position: Int          // 0 (closed/lowered) ... 100 (open/raised)

    var isUnavailable: Bool { state == "unavailable" || state == "unknown" }
    var isMoving: Bool { state == "opening" || state == "closing" }
    var isOpen: Bool { position > 5 }
}

struct HABlindPair: Identifiable, Equatable {
    let id: String             // e.g. "左1窗帘"
    let side: HABlindSide
    let index: Int             // 1...9
    let title: String          // e.g. "左1窗帘"
    var day: HABlindMotor?
    var night: HABlindMotor?

    var codeTag: String {
        String(format: "%@-%02d", side == .left ? "L" : "R", index)
    }
}

struct HAFp400Telemetry: Equatable {
    var occupied: Bool?
    var illuminanceLux: Double?
}

enum CurtainOrchestrationPhase: Equatable {
    case reading
    case dispatching
    case moving
    case remediating
    case succeeded
    case warning
    case stopped
}

struct CurtainOrchestrationStatus: Equatable {
    var phase: CurtainOrchestrationPhase
    var title: String
    var detail: String
    var completedCount: Int
    var totalCount: Int
    var isWarning: Bool = false

    var isRunning: Bool {
        switch phase {
        case .reading, .dispatching, .moving, .remediating:
            return true
        case .succeeded, .warning, .stopped:
            return false
        }
    }
}

enum CurtainGoal: Equatable {
    case allOpen
    case softDaylight
    case fullBlackout
    case wingLayer(side: HABlindSide?, layer: HABlindLayer, open: Bool)

    var displayTitle: String {
        switch self {
        case .allOpen: return "全通透采光"
        case .softDaylight: return "柔光迎宾"
        case .fullBlackout: return "全遮光演艺"
        case .wingLayer(let side, let layer, let open):
            let s = side?.shortTitle ?? "全场"
            return "\(s)\(layer.rawValue)\(open ? "全升" : "全降")"
        }
    }
}

enum HAConnectionStatus: Equatable {
    case unconfigured
    case connecting
    case connected
    case demo
    case error(String)

    var label: String {
        switch self {
        case .unconfigured: return "未配置"
        case .connecting: return "连接中..."
        case .connected: return "已连接 HA"
        case .demo: return "演示模式"
        case .error(let msg): return msg
        }
    }

    var isOnline: Bool {
        self == .connected || self == .demo
    }
}

// MARK: - Home Assistant Service (LAN Discovery + REST + Real-Time WebSocket)

@MainActor
final class HomeAssistantService: ObservableObject {
    @Published var serverName: String {
        didSet { UserDefaults.standard.set(serverName, forKey: Self.nameKey) }
    }
    @Published var baseURL: String {
        didSet { UserDefaults.standard.set(baseURL, forKey: Self.urlKey) }
    }
    @Published var token: String {
        didSet { UserDefaults.standard.set(token, forKey: Self.tokenKey) }
    }
    @Published var status: HAConnectionStatus = .unconfigured
    @Published var blinds: [HABlindPair] = []
    @Published var fp400 = HAFp400Telemetry()
    @Published var orchestration: CurtainOrchestrationStatus? = nil

    static let excludedBlindTitles: Set<String> = ["左9窗帘"]
    private static let topThreshold = 92
    private static let bottomThreshold = 8
    private static let gatewayStaggerNs: UInt64 = 220_000_000
    private static let remedialStaggerNs: UInt64 = 320_000_000
    private static let startAckWaitNs: UInt64 = 3_200_000_000
    private static let pollIntervalNs: UInt64 = 2_800_000_000
    private static let settleDebounceNs: UInt64 = 2_200_000_000
    private static let maxTravelWaitSec: TimeInterval = 125
    private static let maxRemedialPasses = 2

    // LAN Auto-Discovery State
    @Published var isScanning: Bool = false
    @Published var scanProgress: Double = 0
    @Published var scanSubnet: String = ""
    @Published var scanStatusText: String = "准备扫描局域网 Home Assistant"
    @Published var discoveredHosts: [DiscoveredHomeAssistant] = []
    /// Non-nil triggers the global "发现局域网 Home Assistant，是否添加？" prompt sheet
    @Published var pendingDiscoveredPrompt: DiscoveredHomeAssistant? = nil

    private static let nameKey = "umx_ha_server_name_v1"
    private static let urlKey = "umx_ha_base_url_v1"
    private static let tokenKey = "umx_ha_access_token_v1"
    private static let clearedKey = "umx_ha_explicitly_cleared_v1"
    private static let ignoredHostsKey = "umx_ha_ignored_hosts_v1"

    private let session: URLSession
    private var wsTask: URLSessionWebSocketTask?
    private var reconnectTask: Task<Void, Never>?
    private var scanTask: Task<Void, Never>?
    private var orchestrationTask: Task<Void, Never>?
    private var orchestrationRunId: Int = 0
    private var rawEntities: [String: RawEntityState] = [:]
    private var wsMsgId: Int = 1
    private var isManualDisconnect = false
    private var dismissedInSession = Set<String>()

    private struct RawEntityState {
        var entityId: String
        var state: String
        var friendlyName: String
        var currentPosition: Int?
    }

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 6
        cfg.timeoutIntervalForResource = 12
        self.session = URLSession(configuration: cfg)

        let explicitlyCleared = UserDefaults.standard.bool(forKey: Self.clearedKey)
        let bundled: (url: String?, token: String?) = explicitlyCleared ? (nil, nil) : Self.loadBundledDefaults()

        let savedName = UserDefaults.standard.string(forKey: Self.nameKey)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let savedURL = UserDefaults.standard.string(forKey: Self.urlKey)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let savedToken = UserDefaults.standard.string(forKey: Self.tokenKey)?.trimmingCharacters(in: .whitespacesAndNewlines)

        self.serverName = (savedName?.isEmpty == false) ? savedName! : "展厅 Home Assistant"
        self.baseURL = (savedURL?.isEmpty == false) ? savedURL! : (bundled.url ?? "")
        self.token = (savedToken?.isEmpty == false) ? savedToken! : (bundled.token ?? "")

        Task { @MainActor [weak self] in
            guard let self else { return }
            if !self.token.isEmpty && !self.baseURL.isEmpty {
                // 已配置 HA 时直接连接，不再后台扫描整个网段（254 × 2 个探测请求）；
                // 需要更换 HA 时可在设置页手动点「扫描」
                self.connect()
            } else {
                // 未配置时自动扫描局域网并弹窗询问是否添加
                self.scanLAN(promptIfFound: true)
            }
        }
    }

    private static func loadBundledDefaults() -> (url: String?, token: String?) {
        guard let plistURL = Bundle.main.url(forResource: "HomeAssistantLocal", withExtension: "plist"),
              let data = try? Data(contentsOf: plistURL),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return (nil, nil)
        }
        return (dict["HA_URL"] as? String, dict["HA_TOKEN"] as? String)
    }

    var normalizedBaseURL: String {
        Self.normalizeURL(baseURL)
    }

    static func normalizeURL(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        if !s.isEmpty && !s.hasPrefix("http://") && !s.hasPrefix("https://") {
            s = "http://\(s)"
        }
        return s
    }

    private var ignoredHosts: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Self.ignoredHostsKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: Self.ignoredHostsKey) }
    }

    // MARK: - Discovery Prompt Management

    func dismissPromptForSession(_ host: DiscoveredHomeAssistant) {
        dismissedInSession.insert(host.id)
        if pendingDiscoveredPrompt?.id == host.id {
            pendingDiscoveredPrompt = nil
        }
    }

    func ignoreDiscoveredHost(_ host: DiscoveredHomeAssistant) {
        var set = ignoredHosts
        set.insert(host.id)
        ignoredHosts = set
        dismissedInSession.insert(host.id)
        if pendingDiscoveredPrompt?.id == host.id {
            pendingDiscoveredPrompt = nil
        }
    }

    func resetIgnoredHosts() {
        ignoredHosts = []
        dismissedInSession.removeAll()
    }

    /// Removes current HA configuration so the user can reconfigure or test auto-discovery cleanly
    func clearConfiguration() {
        isManualDisconnect = true
        reconnectTask?.cancel()
        closeWebSocket()
        UserDefaults.standard.set(true, forKey: Self.clearedKey)
        serverName = "展厅 Home Assistant"
        baseURL = ""
        token = ""
        rawEntities = [:]
        blinds = []
        fp400 = HAFp400Telemetry()
        status = .unconfigured
        resetIgnoredHosts()
    }

    /// Validates URL + token against /api/states before persisting
    func verifyAndSave(name: String, rawURL: String, rawToken: String) async throws -> Int {
        let cleanURL = Self.normalizeURL(rawURL)
        let cleanToken = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanURL.isEmpty, let url = URL(string: "\(cleanURL)/api/states") else {
            throw NSError(domain: "HA", code: -1, userInfo: [NSLocalizedDescriptionKey: "Home Assistant 地址格式不正确"])
        }
        guard !cleanToken.isEmpty else {
            throw NSError(domain: "HA", code: -2, userInfo: [NSLocalizedDescriptionKey: "请填写长期访问令牌（Long-Lived Access Token）"])
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 5
        req.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw NSError(domain: "HA", code: -3, userInfo: [NSLocalizedDescriptionKey: "无法连接到 \(cleanURL)"])
        }
        if http.statusCode == 401 {
            throw NSError(domain: "HA", code: 401, userInfo: [NSLocalizedDescriptionKey: "访问令牌无效或已过期（HTTP 401）"])
        }
        guard (200...299).contains(http.statusCode),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw NSError(domain: "HA", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "服务返回异常状态码 HTTP \(http.statusCode)"])
        }

        UserDefaults.standard.set(false, forKey: Self.clearedKey)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.serverName = trimmedName.isEmpty ? "展厅 Home Assistant" : trimmedName
        self.baseURL = cleanURL
        self.token = cleanToken
        self.pendingDiscoveredPrompt = nil

        var map: [String: RawEntityState] = [:]
        for item in arr {
            if let parsed = parseRawEntity(item) {
                map[parsed.entityId] = parsed
            }
        }
        self.rawEntities = map
        self.rebuildModels()
        self.status = .connected
        self.isManualDisconnect = false
        self.openWebSocket()
        return self.blinds.count
    }

    // MARK: - LAN Auto-Discovery (Probes /auth/providers on ports 80 & 8123)

    func stopScan() {
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
    }

    func scanLAN(promptIfFound: Bool = true, ignoreExclusions: Bool = false) {
        stopScan()
        discoveredHosts = []
        scanProgress = 0
        isScanning = true

        let localIPs = Self.localIPv4Addresses()
        let prefixes: [String] = Array(Set(localIPs.compactMap { ip -> String? in
            let parts = ip.split(separator: ".")
            guard parts.count == 4 else { return nil }
            return "\(parts[0]).\(parts[1]).\(parts[2])"
        })).sorted()

        if let first = prefixes.first {
            scanSubnet = "\(first).0/24"
        } else if let fallback = ConsoleDefaults.fallbackSubnet {
            scanSubnet = "\(fallback).0/24（默认）"
        } else {
            scanSubnet = "未检测到 Wi-Fi 网段"
        }

        // Build deduplicated host candidates: current configured host + common mDNS + full /24 subnet
        var seenHosts = Set<String>()
        var hostCandidates: [String] = []
        func addHost(_ h: String) {
            let clean = h.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, !seenHosts.contains(clean) else { return }
            seenHosts.insert(clean)
            hostCandidates.append(clean)
        }

        if let currentHost = URL(string: normalizedBaseURL)?.host {
            addHost(currentHost)
        }

        let activePrefixes = prefixes.isEmpty ? [ConsoleDefaults.fallbackSubnet].compactMap { $0 } : prefixes
        for prefix in activePrefixes {
            for hostNum in 1...254 {
                addHost("\(prefix).\(hostNum)")
            }
        }

        // Probe ports 80 (HAOS 18+ default) and 8123 (classic HA default)
        var targets: [(host: String, port: Int)] = []
        for h in hostCandidates {
            targets.append((h, 80))
            targets.append((h, 8123))
        }

        let total = max(1, targets.count)
        scanStatusText = "正在扫描 \(scanSubnet) 的 Home Assistant（端口 80 / 8123）..."

        scanTask = Task {
            var completed = 0
            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = 0.55
            cfg.timeoutIntervalForResource = 0.85
            cfg.httpMaximumConnectionsPerHost = 2
            let probeSession = URLSession(configuration: cfg)
            defer { probeSession.invalidateAndCancel() }

            let concurrencyLimit = 56
            var nextIndex = 0

            await withTaskGroup(of: DiscoveredHomeAssistant?.self) { group in
                func enqueueNext() {
                    guard nextIndex < targets.count, !Task.isCancelled else { return }
                    let target = targets[nextIndex]
                    nextIndex += 1
                    group.addTask {
                        await Self.probeHomeAssistant(host: target.host, port: target.port, session: probeSession)
                    }
                }

                for _ in 0..<min(concurrencyLimit, targets.count) {
                    enqueueNext()
                }

                for await result in group {
                    if Task.isCancelled { break }
                    completed += 1
                    self.scanProgress = Double(completed) / Double(total)

                    if let found = result {
                        // Deduplicate by resolved baseURL (avoid listing both homeassistant.local and IP if identical? keep both or prefer IP)
                        if !self.discoveredHosts.contains(where: { $0.baseURL == found.baseURL }) {
                            // Prefer numeric IPv4 over homeassistant.local if both appear
                            if found.host == "homeassistant.local" && self.discoveredHosts.contains(where: { $0.port == found.port }) {
                                // already have IP entry
                            } else {
                                if found.host != "homeassistant.local" {
                                    self.discoveredHosts.removeAll { $0.host == "homeassistant.local" && $0.port == found.port }
                                }
                                self.discoveredHosts.append(found)
                            }
                        }

                        if promptIfFound && self.pendingDiscoveredPrompt == nil {
                            let hasConfiguredHA = !self.token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !self.normalizedBaseURL.isEmpty
                            let isAlreadyConfigured = (Self.normalizeURL(self.baseURL) == found.baseURL && hasConfiguredHA)
                            let isExcluded = !ignoreExclusions && (self.ignoredHosts.contains(found.id) || self.dismissedInSession.contains(found.id))
                            if !hasConfiguredHA && !isAlreadyConfigured && !isExcluded {
                                self.pendingDiscoveredPrompt = found
                            }
                        }
                    }

                    enqueueNext()
                }
            }

            if !Task.isCancelled {
                self.isScanning = false
                self.scanProgress = 1.0
                if self.discoveredHosts.isEmpty {
                    self.scanStatusText = "未在 \(self.scanSubnet) 发现 Home Assistant 服务"
                } else {
                    self.scanStatusText = "扫描完成，发现 \(self.discoveredHosts.count) 台 Home Assistant"
                }
            }
        }
    }

    private nonisolated static func probeHomeAssistant(host: String, port: Int, session: URLSession) async -> DiscoveredHomeAssistant? {
        let urlStr = port == 80 ? "http://\(host)/auth/providers" : "http://\(host):\(port)/auth/providers"
        guard let url = URL(string: urlStr) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 0.55

        let start = Date()
        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let providers = json["providers"] as? [[String: Any]],
                  let haProvider = providers.first(where: { ($0["type"] as? String) == "homeassistant" }) else {
                return nil
            }
            let latency = Int(Date().timeIntervalSince(start) * 1000)
            let name = (haProvider["name"] as? String) ?? "Home Assistant"
            return DiscoveredHomeAssistant(host: host, port: port, latencyMs: latency, providerName: name)
        } catch {
            return nil
        }
    }

    private nonisolated static func localIPv4Addresses() -> [String] {
        var addresses: [String] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return addresses }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let interface = current.pointee
            if interface.ifa_addr.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name.hasPrefix("en") {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(
                        interface.ifa_addr,
                        socklen_t(interface.ifa_addr.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    ) == 0 {
                        let ip = String(cString: hostname)
                        if !ip.hasPrefix("127.") && !ip.hasPrefix("169.254.") {
                            addresses.append(ip)
                        }
                    }
                }
            }
            ptr = interface.ifa_next
        }
        return addresses
    }

    // MARK: - Computed Summaries

    var leftBlinds: [HABlindPair] {
        blinds.filter { $0.side == .left }.sorted { $0.index < $1.index }
    }

    var rightBlinds: [HABlindPair] {
        blinds.filter { $0.side == .right }.sorted { $0.index < $1.index }
    }

    var loweredCount: Int {
        blinds.filter { b in
            (b.day?.position ?? 100) < 95 || (b.night?.position ?? 100) < 95
        }.count
    }

    var averageDayPosition: Int {
        let vals = blinds.compactMap { $0.day?.position }
        guard !vals.isEmpty else { return 100 }
        return vals.reduce(0, +) / vals.count
    }

    var averageNightPosition: Int {
        let vals = blinds.compactMap { $0.night?.position }
        guard !vals.isEmpty else { return 100 }
        return vals.reduce(0, +) / vals.count
    }

    // MARK: - Demo Mode

    func enterDemoMode() {
        disconnect()
        status = .demo
        var demo: [HABlindPair] = []
        for side in HABlindSide.allCases {
            for idx in 1...9 {
                let name = "\(side.rawValue)\(idx)窗帘"
                demo.append(HABlindPair(
                    id: name,
                    side: side,
                    index: idx,
                    title: name,
                    day: HABlindMotor(entityId: "demo.\(side == .left ? "l" : "r")\(idx)_day", state: "open", position: 100),
                    night: HABlindMotor(entityId: "demo.\(side == .left ? "l" : "r")\(idx)_night", state: idx <= 3 ? "closed" : "open", position: idx <= 3 ? 0 : 100)
                ))
            }
        }
        blinds = demo
        fp400 = HAFp400Telemetry(occupied: true, illuminanceLux: 230)
    }

    // MARK: - Connection & WebSocket

    func connect() {
        isManualDisconnect = false
        reconnectTask?.cancel()
        closeWebSocket()

        let urlStr = normalizedBaseURL
        let tok = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !urlStr.isEmpty, !tok.isEmpty else {
            status = .unconfigured
            return
        }

        status = .connecting
        Task {
            do {
                try await fetchAllStates()
                self.status = .connected
                self.openWebSocket()
            } catch {
                self.status = .error("连接失败")
                self.scheduleReconnect()
            }
        }
    }

    func disconnect() {
        isManualDisconnect = true
        reconnectTask?.cancel()
        closeWebSocket()
        status = token.isEmpty ? .unconfigured : .error("已断开")
    }

    func refresh() {
        if status == .demo { return }
        Task {
            do {
                try await fetchAllStates()
                if status != .connected {
                    status = .connected
                    openWebSocket()
                }
            } catch {
                status = .error("刷新失败")
            }
        }
    }

    private func fetchAllStates() async throws {
        guard let url = URL(string: "\(normalizedBaseURL)/api/states") else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.userAuthenticationRequired)
        }
        guard let arr = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw URLError(.cannotParseResponse)
        }

        var map: [String: RawEntityState] = [:]
        for item in arr {
            if let parsed = parseRawEntity(item) {
                map[parsed.entityId] = parsed
            }
        }
        rawEntities = map
        rebuildModels()
    }

    private func parseRawEntity(_ dict: [String: Any]) -> RawEntityState? {
        guard let entityId = dict["entity_id"] as? String else { return nil }
        let state = (dict["state"] as? String) ?? "unknown"
        let attrs = dict["attributes"] as? [String: Any] ?? [:]
        let friendly = (attrs["friendly_name"] as? String) ?? entityId
        let pos: Int?
        if let i = attrs["current_position"] as? Int {
            pos = i
        } else if let d = attrs["current_position"] as? Double {
            pos = Int(d.rounded())
        } else {
            pos = nil
        }
        return RawEntityState(entityId: entityId, state: state, friendlyName: friendly, currentPosition: pos)
    }

    private func rebuildModels() {
        var grouped: [String: (side: HABlindSide, index: Int, title: String, day: HABlindMotor?, night: HABlindMotor?)] = [:]

        for entity in rawEntities.values where entity.entityId.hasPrefix("cover.") {
            let name = entity.friendlyName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let parsed = Self.parseBlindName(name) else { continue }
            if Self.excludedBlindTitles.contains(parsed.baseTitle) { continue }
            let motor = HABlindMotor(
                entityId: entity.entityId,
                state: entity.state,
                position: entity.currentPosition ?? (entity.state == "closed" ? 0 : 100)
            )
            var entry = grouped[parsed.baseTitle] ?? (parsed.side, parsed.index, parsed.baseTitle, nil, nil)
            if parsed.layer == .day {
                entry.day = motor
            } else {
                entry.night = motor
            }
            grouped[parsed.baseTitle] = entry
        }

        blinds = grouped.values
            .map { HABlindPair(id: $0.title, side: $0.side, index: $0.index, title: $0.title, day: $0.day, night: $0.night) }
            .sorted { lhs, rhs in
                if lhs.side != rhs.side { return lhs.side == .left }
                return lhs.index < rhs.index
            }

        var occ: Bool? = nil
        var lux: Double? = nil
        for entity in rawEntities.values {
            if entity.entityId.contains("fp400") && entity.entityId.hasPrefix("binary_sensor.") {
                if entity.state == "on" { occ = true }
                else if entity.state == "off" { occ = false }
            }
            if entity.entityId.contains("fp400") && entity.entityId.hasPrefix("sensor.") && entity.entityId.contains("zhao_du") {
                if let v = Double(entity.state) { lux = v }
            }
        }
        fp400 = HAFp400Telemetry(occupied: occ, illuminanceLux: lux)
    }

    private static func parseBlindName(_ friendlyName: String) -> (side: HABlindSide, index: Int, baseTitle: String, layer: HABlindLayer)? {
        let side: HABlindSide
        if friendlyName.hasPrefix("左") {
            side = .left
        } else if friendlyName.hasPrefix("右") {
            side = .right
        } else {
            return nil
        }

        let layer: HABlindLayer
        if friendlyName.contains("日帘") {
            layer = .day
        } else if friendlyName.contains("夜帘") {
            layer = .night
        } else {
            return nil
        }

        let afterSide = friendlyName.dropFirst()
        let digits = afterSide.prefix { $0.isNumber }
        guard let idx = Int(digits), idx > 0 else { return nil }
        let baseTitle = "\(side.rawValue)\(idx)窗帘"
        return (side, idx, baseTitle, layer)
    }

    // MARK: - WebSocket Real-Time State Updates

    private func closeWebSocket() {
        wsTask?.cancel(with: .goingAway, reason: nil)
        wsTask = nil
    }

    private func openWebSocket() {
        closeWebSocket()
        let base = normalizedBaseURL
        let wsURLStr: String
        if base.hasPrefix("https://") {
            wsURLStr = "wss://" + base.dropFirst("https://".count) + "/api/websocket"
        } else if base.hasPrefix("http://") {
            wsURLStr = "ws://" + base.dropFirst("http://".count) + "/api/websocket"
        } else {
            return
        }
        guard let url = URL(string: wsURLStr) else { return }
        let task = session.webSocketTask(with: url)
        wsTask = task
        wsMsgId = 1
        task.resume()
        receiveLoop(for: task)
    }

    private func receiveLoop(for task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self, self.wsTask === task else { return }
                switch result {
                case .success(let message):
                    switch message {
                    case .string(let text):
                        self.handleWSMessage(text, on: task)
                    case .data(let data):
                        if let text = String(data: data, encoding: .utf8) {
                            self.handleWSMessage(text, on: task)
                        }
                    @unknown default:
                        break
                    }
                    self.receiveLoop(for: task)
                case .failure:
                    if !self.isManualDisconnect && self.status != .demo {
                        self.status = .connecting
                        self.scheduleReconnect()
                    }
                }
            }
        }
    }

    private func handleWSMessage(_ text: String, on task: URLSessionWebSocketTask) {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = json["type"] as? String else { return }

        switch type {
        case "auth_required":
            sendWSJSON(["type": "auth", "access_token": token.trimmingCharacters(in: .whitespacesAndNewlines)], on: task)
        case "auth_ok":
            status = .connected
            let id = wsMsgId
            wsMsgId += 1
            sendWSJSON(["id": id, "type": "subscribe_events", "event_type": "state_changed"], on: task)
        case "auth_invalid":
            status = .error("令牌无效")
            closeWebSocket()
        case "event":
            guard let ev = json["event"] as? [String: Any],
                  let evData = ev["data"] as? [String: Any],
                  let newState = evData["new_state"] as? [String: Any],
                  let parsed = parseRawEntity(newState) else { return }
            if parsed.entityId.hasPrefix("cover.") || parsed.entityId.contains("fp400") {
                rawEntities[parsed.entityId] = parsed
                rebuildModels()
            }
        default:
            break
        }
    }

    private func sendWSJSON(_ obj: [String: Any], on task: URLSessionWebSocketTask) {
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let str = String(data: data, encoding: .utf8) else { return }
        task.send(.string(str)) { _ in }
    }

    private func scheduleReconnect() {
        reconnectTask?.cancel()
        reconnectTask = Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled, !isManualDisconnect, status != .demo else { return }
            do {
                try await fetchAllStates()
                self.status = .connected
                self.openWebSocket()
            } catch {
                self.scheduleReconnect()
            }
        }
    }

    // MARK: - Blind Control Commands

    /// 触发 HA 开关实体（例如 Aqara 网关同步的「开场秀音源切换」场景虚拟开关）
    func turnOnSwitch(entityId: String) async -> Bool {
        if status == .demo { return true }
        let trimmedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedBaseURL.isEmpty, !trimmedToken.isEmpty,
              let url = URL(string: "\(normalizedBaseURL)/api/services/switch/turn_on") else {
            return false
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(trimmedToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["entity_id": entityId])
        do {
            let (_, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return false }
            return (200...299).contains(http.statusCode)
        } catch {
            return false
        }
    }

    func openCover(entityIds: [String]) async -> Bool {
        await callCoverService("open_cover", entityIds: entityIds, demoPosition: 100)
    }

    func closeCover(entityIds: [String]) async -> Bool {
        await callCoverService("close_cover", entityIds: entityIds, demoPosition: 0)
    }

    func stopCover(entityIds: [String]) async -> Bool {
        await callCoverService("stop_cover", entityIds: entityIds, demoPosition: nil)
    }

    func setCoverPosition(entityIds: [String], position: Int) async -> Bool {
        let clamped = max(0, min(100, position))
        return await callCoverService("set_cover_position", entityIds: entityIds, extra: ["position": clamped], demoPosition: clamped)
    }

    func entityIds(side: HABlindSide? = nil, layer: HABlindLayer? = nil) -> [String] {
        let filtered = side == nil ? blinds : blinds.filter { $0.side == side }
        var ids: [String] = []
        for b in filtered {
            if layer == nil || layer == .day, let id = b.day?.entityId { ids.append(id) }
            if layer == nil || layer == .night, let id = b.night?.entityId { ids.append(id) }
        }
        return ids
    }

    private func callCoverService(
        _ service: String,
        entityIds: [String],
        extra: [String: Any] = [:],
        demoPosition: Int?
    ) async -> Bool {
        guard !entityIds.isEmpty else { return false }

        if status == .demo {
            if let pos = demoPosition {
                applyLocalDemoPosition(entityIds: Set(entityIds), position: pos)
            }
            return true
        }

        guard let url = URL(string: "\(normalizedBaseURL)/api/services/cover/\(service)") else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = ["entity_id": entityIds]
        for (k, v) in extra { body[k] = v }
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (_, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return false
            }
            return true
        } catch {
            return false
        }
    }

    func reloadStates() async -> Bool {
        if status == .demo { return true }
        do {
            try await fetchAllStates()
            if status != .connected {
                status = .connected
            }
            return true
        } catch {
            return false
        }
    }

    func dismissOrchestrationBanner() {
        if orchestration?.isRunning == false {
            orchestration = nil
        }
    }

    // MARK: - State-Aware Coupled-Rail Closed-Loop Curtain Orchestrator

    private struct BlindCommandStep {
        let blind: HABlindPair
        let entityId: String
        let service: String // "open_cover" or "close_cover"
        let stopFirstIds: [String]
    }

    private enum BlindPlanResult {
        case satisfied
        case alreadyMovingTowardTarget
        case unavailable
        case command(BlindCommandStep)
    }

    private func scopedBlinds(for goal: CurtainGoal) -> [HABlindPair] {
        let active = blinds.filter { !Self.excludedBlindTitles.contains($0.title) }
        switch goal {
        case .allOpen, .softDaylight, .fullBlackout:
            return active
        case .wingLayer(let side, _, _):
            guard let side else { return active }
            return active.filter { $0.side == side }
        }
    }

    private func planStep(for blind: HABlindPair, goal: CurtainGoal) -> BlindPlanResult {
        guard let day = blind.day, let night = blind.night else { return .unavailable }
        if day.isUnavailable && night.isUnavailable { return .unavailable }

        let dPos = day.position
        let nPos = night.position
        let dMoving = day.isMoving
        let nMoving = night.isMoving

        switch goal {
        case .allOpen:
            if day.isUnavailable || night.isUnavailable { return .unavailable }
            if !dMoving && !nMoving && dPos >= Self.topThreshold && nPos >= Self.topThreshold {
                return .satisfied
            }
            var stops: [String] = []
            if day.state == "closing" { stops.append(day.entityId) }
            if night.state == "closing" { stops.append(night.entityId) }

            if nPos < Self.topThreshold || night.state == "opening" {
                if night.state == "opening" && !dMoving { return .alreadyMovingTowardTarget }
                if dMoving && day.state != "closing" { stops.append(day.entityId) }
                return .command(BlindCommandStep(blind: blind, entityId: night.entityId, service: "open_cover", stopFirstIds: stops))
            } else {
                if day.state == "opening" && !nMoving { return .alreadyMovingTowardTarget }
                if nMoving && night.state != "closing" { stops.append(night.entityId) }
                return .command(BlindCommandStep(blind: blind, entityId: day.entityId, service: "open_cover", stopFirstIds: stops))
            }

        case .softDaylight:
            if day.isUnavailable || night.isUnavailable { return .unavailable }
            if !dMoving && !nMoving && dPos <= Self.bottomThreshold && nPos <= Self.bottomThreshold {
                return .satisfied
            }
            var stops: [String] = []
            if day.state == "opening" { stops.append(day.entityId) }
            if night.state == "opening" { stops.append(night.entityId) }

            if dPos > Self.bottomThreshold || day.state == "closing" {
                if day.state == "closing" && !nMoving { return .alreadyMovingTowardTarget }
                if nMoving && night.state != "opening" { stops.append(night.entityId) }
                return .command(BlindCommandStep(blind: blind, entityId: day.entityId, service: "close_cover", stopFirstIds: stops))
            } else {
                if night.state == "closing" && !dMoving { return .alreadyMovingTowardTarget }
                if dMoving && day.state != "opening" { stops.append(day.entityId) }
                return .command(BlindCommandStep(blind: blind, entityId: night.entityId, service: "close_cover", stopFirstIds: stops))
            }

        case .fullBlackout:
            if day.isUnavailable || night.isUnavailable { return .unavailable }
            if !dMoving && !nMoving && dPos >= Self.topThreshold && nPos <= Self.bottomThreshold {
                return .satisfied
            }
            // Subcase 1: Day already at top, only lower Night
            if dPos >= Self.topThreshold && nPos > Self.bottomThreshold {
                var stops: [String] = []
                if dMoving { stops.append(day.entityId) }
                if night.state == "opening" { stops.append(night.entityId) }
                if night.state == "closing" && !dMoving { return .alreadyMovingTowardTarget }
                return .command(BlindCommandStep(blind: blind, entityId: night.entityId, service: "close_cover", stopFirstIds: stops))
            }
            // Subcase 2 (from softDaylight [0,0]) & Subcase 3 (intermediate [50,25] Stage 1): raise Day to top first
            var stops: [String] = []
            if nMoving { stops.append(night.entityId) }
            if day.state == "closing" { stops.append(day.entityId) }
            if day.state == "opening" && !nMoving { return .alreadyMovingTowardTarget }
            return .command(BlindCommandStep(blind: blind, entityId: day.entityId, service: "open_cover", stopFirstIds: stops))

        case .wingLayer(_, let layer, let open):
            let primary = layer == .day ? day : night
            let sibling = layer == .day ? night : day
            if primary.isUnavailable { return .unavailable }
            let targetOk = open ? (primary.position >= Self.topThreshold) : (primary.position <= Self.bottomThreshold)
            if !primary.isMoving && !sibling.isMoving && targetOk {
                return .satisfied
            }
            let wantMovingState = open ? "opening" : "closing"
            if primary.state == wantMovingState && !sibling.isMoving {
                return .alreadyMovingTowardTarget
            }
            var stops: [String] = []
            if sibling.isMoving { stops.append(sibling.entityId) }
            if primary.isMoving && primary.state != wantMovingState { stops.append(primary.entityId) }
            return .command(BlindCommandStep(
                blind: blind,
                entityId: primary.entityId,
                service: open ? "open_cover" : "close_cover",
                stopFirstIds: stops
            ))
        }
    }

    private func interleaveByGateway(_ steps: [BlindCommandStep]) -> [[BlindCommandStep]] {
        let left = steps.filter { $0.blind.side == .left }.sorted { $0.blind.index < $1.blind.index }
        let right = steps.filter { $0.blind.side == .right }.sorted { $0.blind.index < $1.blind.index }
        let maxLen = max(left.count, right.count)
        var slots: [[BlindCommandStep]] = []
        for i in 0..<maxLen {
            var slot: [BlindCommandStep] = []
            if i < left.count { slot.append(left[i]) }
            if i < right.count { slot.append(right[i]) }
            if !slot.isEmpty { slots.append(slot) }
        }
        return slots
    }

    private func isGoalSatisfied(for blind: HABlindPair, goal: CurtainGoal) -> Bool {
        if case .satisfied = planStep(for: blind, goal: goal) { return true }
        return false
    }

    func startClosedLoop(goal: CurtainGoal, onToast: @escaping (String, Bool) -> Void) {
        orchestrationRunId += 1
        let runId = orchestrationRunId
        orchestrationTask?.cancel()

        if status == .demo {
            let scoped = scopedBlinds(for: goal)
            for b in scoped {
                switch goal {
                case .allOpen:
                    if let d = b.day?.entityId { applyLocalDemoPosition(entityIds: [d], position: 100) }
                    if let n = b.night?.entityId { applyLocalDemoPosition(entityIds: [n], position: 100) }
                case .softDaylight:
                    if let d = b.day?.entityId { applyLocalDemoPosition(entityIds: [d], position: 0) }
                    if let n = b.night?.entityId { applyLocalDemoPosition(entityIds: [n], position: 0) }
                case .fullBlackout:
                    if let d = b.day?.entityId { applyLocalDemoPosition(entityIds: [d], position: 100) }
                    if let n = b.night?.entityId { applyLocalDemoPosition(entityIds: [n], position: 0) }
                case .wingLayer(_, let layer, let open):
                    let pos = open ? 100 : 0
                    if layer == .day, let d = b.day?.entityId {
                        applyLocalDemoPosition(entityIds: [d], position: pos)
                        if !open, let n = b.night?.entityId { applyLocalDemoPosition(entityIds: [n], position: 0) }
                    } else if layer == .night, let n = b.night?.entityId {
                        applyLocalDemoPosition(entityIds: [n], position: pos)
                        if open, let d = b.day?.entityId { applyLocalDemoPosition(entityIds: [d], position: 100) }
                    }
                }
            }
            orchestration = CurtainOrchestrationStatus(
                phase: .succeeded,
                title: goal.displayTitle,
                detail: "演示模式：\(scoped.count)/\(scoped.count) 扇已到位",
                completedCount: scoped.count,
                totalCount: scoped.count
            )
            onToast("已执行：\(goal.displayTitle)（演示模式 \(scoped.count) 扇）", false)
            return
        }

        orchestration = CurtainOrchestrationStatus(
            phase: .reading,
            title: goal.displayTitle,
            detail: "正在读取全部窗帘实时状态...",
            completedCount: 0,
            totalCount: scopedBlinds(for: goal).count
        )

        orchestrationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            @MainActor func stillActive() -> Bool {
                !Task.isCancelled && self.orchestrationRunId == runId
            }

            // Phase 0: Read fresh ground-truth states from Home Assistant
            let loaded = await self.reloadStates()
            guard stillActive() else { return }
            if !loaded {
                self.orchestration = CurtainOrchestrationStatus(
                    phase: .warning,
                    title: goal.displayTitle,
                    detail: "无法读取 Home Assistant 窗帘状态，请检查网络",
                    completedCount: 0,
                    totalCount: 0,
                    isWarning: true
                )
                onToast("读取窗帘实时状态失败", true)
                return
            }

            var scoped = self.scopedBlinds(for: goal)
            let onlineBlinds = scoped.filter {
                if case .unavailable = self.planStep(for: $0, goal: goal) { return false }
                return true
            }
            let total = onlineBlinds.count
            guard total > 0 else {
                self.orchestration = CurtainOrchestrationStatus(
                    phase: .warning,
                    title: goal.displayTitle,
                    detail: "未发现可用窗帘实体",
                    completedCount: 0,
                    totalCount: 0,
                    isWarning: true
                )
                onToast("未发现可用窗帘，请检查 Home Assistant", true)
                return
            }

            // Compute initial plan
            var initialCommands: [BlindCommandStep] = []
            var alreadySatisfied = 0
            var alreadyMoving = 0
            for b in onlineBlinds {
                switch self.planStep(for: b, goal: goal) {
                case .satisfied: alreadySatisfied += 1
                case .alreadyMovingTowardTarget: alreadyMoving += 1
                case .unavailable: break
                case .command(let step): initialCommands.append(step)
                }
            }

            if initialCommands.isEmpty && alreadyMoving == 0 {
                self.orchestration = CurtainOrchestrationStatus(
                    phase: .succeeded,
                    title: goal.displayTitle,
                    detail: "全部 \(total)/\(total) 扇已在目标位置，无需重复动作",
                    completedCount: total,
                    totalCount: total
                )
                onToast("\(goal.displayTitle)：全部 \(total) 扇已到位", false)
                return
            }

            // Phase 1A: Stop any conflictingly-moving sibling/opposite motors first
            let allStopIds = Array(Set(initialCommands.flatMap { $0.stopFirstIds }))
            if !allStopIds.isEmpty {
                self.orchestration = CurtainOrchestrationStatus(
                    phase: .dispatching,
                    title: goal.displayTitle,
                    detail: "检测到 \(allStopIds.count) 路反向运行中，先防撞停止再切换...",
                    completedCount: alreadySatisfied,
                    totalCount: total
                )
                _ = await self.callCoverService("stop_cover", entityIds: allStopIds, demoPosition: nil)
                try? await Task.sleep(nanoseconds: 650_000_000)
                guard stillActive() else { return }
                _ = await self.reloadStates()
                guard stillActive() else { return }

                // Re-plan after stopping
                scoped = self.scopedBlinds(for: goal)
                initialCommands = []
                alreadySatisfied = 0
                for b in scoped {
                    switch self.planStep(for: b, goal: goal) {
                    case .satisfied: alreadySatisfied += 1
                    case .command(let step): initialCommands.append(step)
                    case .alreadyMovingTowardTarget, .unavailable: break
                    }
                }
            }

            // Phase 1B: Gateway-interleaved staggered dispatch (max 1 Left + 1 Right per 220ms)
            if !initialCommands.isEmpty {
                let slots = self.interleaveByGateway(initialCommands)
                self.orchestration = CurtainOrchestrationStatus(
                    phase: .dispatching,
                    title: goal.displayTitle,
                    detail: "正在双网关错峰下发 \(initialCommands.count) 扇（跳过已到位 \(alreadySatisfied) 扇）...",
                    completedCount: alreadySatisfied,
                    totalCount: total
                )
                onToast("已启动「\(goal.displayTitle)」：错峰调整 \(initialCommands.count) 扇，完成后自动复检", false)

                for (idx, slot) in slots.enumerated() {
                    guard stillActive() else { return }
                    await withTaskGroup(of: Void.self) { grp in
                        for step in slot {
                            grp.addTask {
                                _ = await self.callCoverService(step.service, entityIds: [step.entityId], demoPosition: nil)
                            }
                        }
                    }
                    if idx + 1 < slots.count {
                        try? await Task.sleep(nanoseconds: Self.gatewayStaggerNs)
                    }
                }

                // Phase 2: Fast Start-ACK Verification (t + 3.2s)
                try? await Task.sleep(nanoseconds: Self.startAckWaitNs)
                guard stillActive() else { return }
                _ = await self.reloadStates()
                guard stillActive() else { return }

                let commandedIds = Set(initialCommands.map { $0.blind.id })
                let refreshedById = Dictionary(uniqueKeysWithValues: self.scopedBlinds(for: goal).map { ($0.id, $0) })
                var missedStart: [BlindCommandStep] = []
                for step in initialCommands {
                    guard let fresh = refreshedById[step.blind.id] else { continue }
                    let moving = (fresh.day?.isMoving == true) || (fresh.night?.isMoving == true)
                    if !moving && !self.isGoalSatisfied(for: fresh, goal: goal) {
                        if case .command(let retryStep) = self.planStep(for: fresh, goal: goal) {
                            missedStart.append(retryStep)
                        }
                    }
                }
                if !missedStart.isEmpty {
                    let names = missedStart.map { $0.blind.title.replacingOccurrences(of: "窗帘", with: "") }.joined(separator: "、")
                    self.orchestration = CurtainOrchestrationStatus(
                        phase: .remediating,
                        title: goal.displayTitle,
                        detail: "启动确认发现 \(names) 未响应，正在立即补发...",
                        completedCount: alreadySatisfied,
                        totalCount: total
                    )
                    for (idx, step) in missedStart.enumerated() {
                        guard stillActive() else { return }
                        _ = await self.callCoverService(step.service, entityIds: [step.entityId], demoPosition: nil)
                        if idx + 1 < missedStart.count {
                            try? await Task.sleep(nanoseconds: Self.remedialStaggerNs)
                        }
                    }
                    _ = commandedIds
                }
            } else {
                onToast("「\(goal.displayTitle)」运行中，到位后将自动复检", false)
            }

            // Phase 3: Wait for Travel + 2.2s Settle Debounce + Full Inspection & Up to 2 Remedial Passes
            for pass in 0...Self.maxRemedialPasses {
                guard stillActive() else { return }
                let waitStart = Date()
                while stillActive() {
                    _ = await self.reloadStates()
                    guard stillActive() else { return }
                    let currentScoped = self.scopedBlinds(for: goal).filter {
                        if case .unavailable = self.planStep(for: $0, goal: goal) { return false }
                        return true
                    }
                    let movingCount = currentScoped.filter { ($0.day?.isMoving == true) || ($0.night?.isMoving == true) }.count
                    let doneCount = currentScoped.filter { self.isGoalSatisfied(for: $0, goal: goal) }.count
                    self.orchestration = CurtainOrchestrationStatus(
                        phase: pass == 0 ? .moving : .remediating,
                        title: goal.displayTitle,
                        detail: movingCount > 0
                            ? "窗帘运行中：\(movingCount) 扇移动中 · 已到位 \(doneCount)/\(total)"
                            : "电机已停止，正在等待位置上报防抖校验...",
                        completedCount: doneCount,
                        totalCount: total
                    )
                    if movingCount == 0 {
                        break
                    }
                    if Date().timeIntervalSince(waitStart) >= Self.maxTravelWaitSec {
                        break
                    }
                    try? await Task.sleep(nanoseconds: Self.pollIntervalNs)
                }

                guard stillActive() else { return }
                // 2.2s settle buffer for Matter ~0.55s final position report lag
                try? await Task.sleep(nanoseconds: Self.settleDebounceNs)
                guard stillActive() else { return }
                _ = await self.reloadStates()
                guard stillActive() else { return }

                let currentScoped = self.scopedBlinds(for: goal).filter {
                    if case .unavailable = self.planStep(for: $0, goal: goal) { return false }
                    return true
                }
                var missingSteps: [BlindCommandStep] = []
                var doneCount = 0
                for b in currentScoped {
                    switch self.planStep(for: b, goal: goal) {
                    case .satisfied:
                        doneCount += 1
                    case .command(let step):
                        missingSteps.append(step)
                    case .alreadyMovingTowardTarget, .unavailable:
                        break
                    }
                }

                if missingSteps.isEmpty {
                    self.orchestration = CurtainOrchestrationStatus(
                        phase: .succeeded,
                        title: goal.displayTitle,
                        detail: "闭环校验通过：\(doneCount)/\(total) 扇已全部到位",
                        completedCount: doneCount,
                        totalCount: total
                    )
                    onToast("「\(goal.displayTitle)」复检通过：\(doneCount)/\(total) 扇已全部到位", false)
                    return
                }

                let missingNames = missingSteps.map { $0.blind.title.replacingOccurrences(of: "窗帘", with: "") }.joined(separator: "、")
                if pass < Self.maxRemedialPasses {
                    self.orchestration = CurtainOrchestrationStatus(
                        phase: .remediating,
                        title: goal.displayTitle,
                        detail: "复检发现 \(missingNames) 未到位，正在单扇补操作（第 \(pass + 1) 轮）...",
                        completedCount: doneCount,
                        totalCount: total
                    )
                    onToast("复检发现 \(missingNames) 未到位，正在单扇补操作", false)

                    // Stop any conflicting motors before remedial commands
                    let remStops = Array(Set(missingSteps.flatMap { $0.stopFirstIds }))
                    if !remStops.isEmpty {
                        _ = await self.callCoverService("stop_cover", entityIds: remStops, demoPosition: nil)
                        try? await Task.sleep(nanoseconds: 600_000_000)
                        guard stillActive() else { return }
                    }

                    for (idx, step) in missingSteps.enumerated() {
                        guard stillActive() else { return }
                        _ = await self.callCoverService(step.service, entityIds: [step.entityId], demoPosition: nil)
                        if idx + 1 < missingSteps.count {
                            try? await Task.sleep(nanoseconds: Self.remedialStaggerNs)
                        }
                    }
                    // Give motors time to transition into opening/closing before next poll loop
                    try? await Task.sleep(nanoseconds: Self.startAckWaitNs)
                } else {
                    self.orchestration = CurtainOrchestrationStatus(
                        phase: .warning,
                        title: goal.displayTitle,
                        detail: "补操作后仍有未到位：\(missingNames)（请检查电机电源或轨道）",
                        completedCount: doneCount,
                        totalCount: total,
                        isWarning: true
                    )
                    onToast("「\(goal.displayTitle)」部分窗帘未到位：\(missingNames)", true)
                    return
                }
            }
        }
    }

    func emergencyStopCurtains(side: HABlindSide? = nil, layer: HABlindLayer? = nil) async -> Bool {
        orchestrationRunId += 1
        orchestrationTask?.cancel()
        orchestrationTask = nil

        let ids = entityIds(side: side, layer: layer)
        guard !ids.isEmpty else { return false }

        let ok = await callCoverService("stop_cover", entityIds: ids, demoPosition: nil)
        let scopeTitle = side?.shortTitle ?? "全部"
        orchestration = CurtainOrchestrationStatus(
            phase: .stopped,
            title: "\(scopeTitle)急停",
            detail: "已中止闭环复检并下发急停指令",
            completedCount: 0,
            totalCount: blinds.count
        )
        return ok
    }

    func controlSingleMotorSafe(entityId: String, service: String, position: Int? = nil) async -> Bool {
        if status != .demo, service != "stop_cover" {
            // If sibling rail on the same blind is currently moving, stop it first to avoid Aqara anti-collision halt
            if let pair = blinds.first(where: { $0.day?.entityId == entityId || $0.night?.entityId == entityId }) {
                let sibling = (pair.day?.entityId == entityId) ? pair.night : pair.day
                if let sib = sibling, sib.isMoving {
                    _ = await callCoverService("stop_cover", entityIds: [sib.entityId], demoPosition: nil)
                    try? await Task.sleep(nanoseconds: 450_000_000)
                }
            }
        }
        if let pos = position {
            let clamped = max(0, min(100, pos))
            return await callCoverService("set_cover_position", entityIds: [entityId], extra: ["position": clamped], demoPosition: clamped)
        }
        let demoPos: Int? = service == "open_cover" ? 100 : (service == "close_cover" ? 0 : nil)
        return await callCoverService(service, entityIds: [entityId], demoPosition: demoPos)
    }

    private func applyLocalDemoPosition(entityIds: Set<String>, position: Int) {
        for i in blinds.indices {
            if var d = blinds[i].day, entityIds.contains(d.entityId) {
                d.position = position
                d.state = position == 0 ? "closed" : "open"
                blinds[i].day = d
            }
            if var n = blinds[i].night, entityIds.contains(n.entityId) {
                n.position = position
                n.state = position == 0 ? "closed" : "open"
                blinds[i].night = n
            }
        }
    }
}
