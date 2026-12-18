import Foundation
import SwiftUI
import Combine

enum ConnectionStatus: Equatable {
    case disconnected
    case connecting
    case connected
    case needsLogin
    case demo
    case error(String)

    var label: String {
        switch self {
        case .disconnected: return "未连接"
        case .connecting: return "连接中..."
        case .connected: return "已连接控台"
        case .needsLogin: return "需要登录"
        case .demo: return "演示模式"
        case .error(let msg): return msg
        }
    }

    var dotColor: Color {
        switch self {
        case .connected: return ConsoleTheme.emerald
        case .connecting: return ConsoleTheme.amber
        case .demo: return ConsoleTheme.gold
        case .needsLogin: return ConsoleTheme.amber
        case .disconnected, .error: return ConsoleTheme.crimson
        }
    }
}

enum PadDisplayMode: String, CaseIterable {
    case guide = "讲解大按键"
    case matrix = "全矩阵"
}

struct ToastNotice: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let isError: Bool
}

@MainActor
final class ConsoleStore: ObservableObject {
    @Published var state: ConsoleState?
    @Published var connectionStatus: ConnectionStatus = .disconnected
    @Published var destination: SidebarDestination = .device(.overview)
    @Published var padDisplayMode: PadDisplayMode = .guide
    @Published var isEditMode: Bool = false
    @Published var isScreenLocked: Bool = false
    @Published var toast: ToastNotice?
    let discovery = LANDiscoveryService()
    let ha = HomeAssistantService()
    private var haCancellable: AnyCancellable?

    // PVE Unified Gateway (CT 155 umx-showroom-bridge: SSE + coalesced control)
    @Published var gatewayState: GatewayState?
    @Published var gatewayOnline: Bool = false
    @Published var gatewayURLString: String {
        didSet {
            UserDefaults.standard.set(gatewayURLString, forKey: Self.gatewayURLKey)
            restartGateway()
        }
    }
    private var gatewayTask: Task<Void, Never>?
    private var gatewayClient: ShowroomGatewayClient?
    private var lastLocalMembraneColorEdit: Date = .distantPast
    private var lastLocalOutletEdit: Date = .distantPast

    var useGateway: Bool {
        gatewayOnline && connectionStatus != .demo
    }

    var useGatewayTitan: Bool {
        useGateway && gatewayState?.titan?.writeOk == true
    }

    private static let gatewayURLKey = "showroom_gateway_url_v1"
    private static let openingShowAudioSwitchEntityId = "switch.kai_chang_xiu_yin_yuan_qie_huan"
    private static let customEffectTitlesKey = "umx_custom_effect_titles_v1"

    /// 用户在 iPad 长按自定义的效果名称（持久化到本机）
    @Published var customEffectTitles: [String: String] = [:]
    /// 直接从 Resolume Arena :8080 补拉的缺失缩略图（如 L1:C19/C20, L2:C1..C4）
    @Published var directArenaThumbnails: [String: Data] = [:]
    private var arenaPrefetchInFlight = false

    static let protectedTitanUns: Set<Int> = [136, 80, 115]
    static let fogIdxToLevel: [Int: Int] = [90: 5, 91: 10, 92: 15, 93: 20, 94: 50, 95: 100]

    /// Verified Show "ZT" PlaybackWindow idx -> Titan userNumber map (page 0 only).
    /// Excludes group handles (29, 69, 89, 99) and empty slots (82..84).
    static let lightingIdxToTitanUn: [Int: Int] = [
        // Lasers 1..20
        0: 67, 1: 68, 2: 69, 3: 70, 4: 71, 5: 72, 6: 73, 7: 74, 8: 75, 9: 76,
        10: 77, 11: 78, 12: 79, 13: 87, 14: 88, 15: 89, 16: 90, 17: 91, 18: 92, 19: 93,
        // Laser FX
        20: 61, 21: 62, 22: 94, 23: 95, 24: 65, 25: 64, 26: 132, 27: 63, 28: 66,
        // Membrane Titan cues
        30: 4, 31: 5, 32: 6, 33: 7, 34: 8, 35: 9, 36: 10, 37: 11, 38: 12, 39: 13,
        40: 14, 41: 15, 42: 16, 43: 17, 44: 18, 45: 19, 46: 20, 47: 21, 48: 22,
        49: 42, 50: 43, 51: 44, 52: 45, 53: 46, 54: 47, 55: 48, 56: 49, 57: 50,
        58: 51, 59: 52, 60: 53, 61: 54, 62: 55, 63: 57, 64: 58, 65: 59, 66: 60,
        67: 1, 68: 56,
        // Spotlights & controls
        70: 25, 71: 26, 72: 27, 73: 28, 74: 29, 75: 30, 76: 31, 77: 32, 78: 33, 79: 34,
        80: 23, 81: 24, 85: 3, 87: 136, 88: 137,
        // Fog & wind
        90: 35, 91: 36, 92: 37, 93: 38, 94: 41, 95: 39, 96: 40, 97: 138, 98: 139,
    ]

    // Connection Profile
    @Published var profile: ServerProfile {
        didSet { saveProfile() }
    }
    @Published var savedProfiles: [ServerProfile] {
        didSet { saveProfilesList() }
    }

    // AI Chat state (PVE Unified Gateway + LiteLLM)
    private static let selectedAIModelKey = "umx_ai_selected_model_v1"
    static let defaultAIModels: [GatewayAIModelOption] = [
        GatewayAIModelOption(id: "umx-agent-chat", label: "DeepSeek V4 Flash · 极速直控 (默认)"),
        GatewayAIModelOption(id: "gpt-6-luna", label: "GPT-6 Luna · 轻量快速 (备选)"),
    ]
    static let aiGreetingMessage = AIChatMessage(
        role: "assistant",
        content: "你好，我是 UMX 展厅 AI 总控助手（已接入 PVE LiteLLM）。你可以直接说话或输入指令控制全场设备，或创建定时/周期任务，例如：「3分钟后打开全部窗帘」「开启迎宾全亮并把窗帘调成柔光迎宾」「每天早上9点开启迎宾全亮」「全场调成科技青」「播放开场秀」。"
    )

    @Published var aiMessages: [AIChatMessage] = [ConsoleStore.aiGreetingMessage]
    @Published var isAISending: Bool = false
    @Published var demoSchedules: [GatewayScheduleItem] = []
    @Published var selectedAIModel: String {
        didSet {
            UserDefaults.standard.set(selectedAIModel, forKey: Self.selectedAIModelKey)
        }
    }

    var availableAIModels: [GatewayAIModelOption] {
        if let remote = gatewayState?.ai?.availableModels, !remote.isEmpty {
            return remote
        }
        return Self.defaultAIModels
    }

    var isGatewayAIReady: Bool {
        gatewayOnline && (gatewayState?.ai?.configured != false)
    }

    var activeSchedules: [GatewayScheduleItem] {
        if connectionStatus == .demo {
            return demoSchedules
        }
        return gatewayState?.schedules?.items ?? []
    }

    var activeEnabledScheduleCount: Int {
        activeSchedules.filter(\.isEnabled).count
    }

    var nextCountdownSchedule: GatewayScheduleItem? {
        activeSchedules
            .filter { !$0.isCron && $0.isEnabled }
            .min(by: { $0.nextRunMs < $1.nextRunMs })
    }

    func clearAIMessages() {
        aiMessages = [Self.aiGreetingMessage]
    }

    func cancelSchedule(id: String) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        if connectionStatus == .demo {
            demoSchedules.removeAll { $0.id == id }
            showToast("已取消定时任务")
            return
        }
        guard let gw = activeGatewayClient else { return }
        Task {
            do {
                try await gw.post("/schedules/cancel", ["id": id])
                showToast("已取消定时任务")
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    func cancelAllSchedules() {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        if connectionStatus == .demo {
            demoSchedules.removeAll()
            showToast("已清空全部定时任务")
            return
        }
        guard let gw = activeGatewayClient else { return }
        Task {
            do {
                try await gw.post("/schedules/cancel", ["cancelAll": true])
                showToast("已清空全部定时任务")
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    func toggleCronSchedule(id: String, enabled: Bool) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        if connectionStatus == .demo {
            if let idx = demoSchedules.firstIndex(where: { $0.id == id }) {
                demoSchedules[idx].enabled = enabled
            }
            showToast(enabled ? "已恢复周期定时" : "已暂停周期定时")
            return
        }
        guard let gw = activeGatewayClient else { return }
        Task {
            do {
                try await gw.post("/schedules/toggle", ["id": id, "enabled": enabled])
                showToast(enabled ? "已恢复周期定时" : "已暂停周期定时")
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    private var client: ConsoleAPIClient
    private var wsTask: URLSessionWebSocketTask?
    private var reconnectTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var isManualDisconnect = false

    private static let profileKey = "exhibition_console_active_profile_v1"
    private static let profilesListKey = "exhibition_console_profiles_list_v1"

    init() {
        let defaultProfile = ServerProfile(name: "展厅主控机", host: ConsoleDefaults.host, port: 8338, useHTTPS: false)
        let loadedProfile: ServerProfile
        if let data = UserDefaults.standard.data(forKey: Self.profileKey),
           let decoded = try? JSONDecoder().decode(ServerProfile.self, from: data) {
            loadedProfile = decoded
        } else {
            loadedProfile = defaultProfile
        }

        let loadedList: [ServerProfile]
        if let data = UserDefaults.standard.data(forKey: Self.profilesListKey),
           let decoded = try? JSONDecoder().decode([ServerProfile].self, from: data),
           !decoded.isEmpty {
            loadedList = decoded
        } else {
            loadedList = [
                loadedProfile,
                ServerProfile(name: "本机调试 (localhost)", host: "127.0.0.1", port: 8338, useHTTPS: false)
            ]
        }

        self.profile = loadedProfile
        self.savedProfiles = loadedList
        self.client = ConsoleAPIClient(profile: loadedProfile)
        self.gatewayURLString = UserDefaults.standard.string(forKey: Self.gatewayURLKey) ?? ConsoleDefaults.gatewayURL
        let storedModel = UserDefaults.standard.string(forKey: Self.selectedAIModelKey) ?? "umx-agent-chat"
        self.selectedAIModel = (storedModel == "umx-agent-chat" || storedModel == "gpt-6-luna") ? storedModel : "umx-agent-chat"
        self.customEffectTitles = (UserDefaults.standard.dictionary(forKey: Self.customEffectTitlesKey) as? [String: String]) ?? [:]

        // 转发 Home Assistant 窗帘状态变化，驱动侧边栏与顶栏实时刷新
        self.haCancellable = self.ha.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }

        // 启动 PVE 统一网关 SSE 订阅
        restartGateway()

        // App 启动：先直连已保存的主控机，只有直连失败才扫描局域网（避免每次冷启动都广播数百个探测请求）
        Task { @MainActor [weak self] in
            await self?.bootstrapConnection()
        }
    }

    // MARK: - Custom Effect Titles & Direct Arena Thumbnail Fallback

    func effectTitle(for key: String, fallback: String) -> String {
        if let custom = customEffectTitles[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom
        }
        return fallback
    }

    func hasCustomEffectTitle(for key: String) -> Bool {
        if let custom = customEffectTitles[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return true
        }
        return false
    }

    func setCustomEffectTitle(_ title: String?, for key: String) {
        let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            customEffectTitles.removeValue(forKey: key)
        } else {
            customEffectTitles[key] = trimmed
        }
        UserDefaults.standard.set(customEffectTitles, forKey: Self.customEffectTitlesKey)
    }

    func prefetchMissingArenaThumbnailsIfNeeded() {
        guard connectionStatus != .demo, !arenaPrefetchInFlight else { return }
        let existingThumbs = state?.devices?.arena?.thumbs ?? [:]
        var targets: [(layer: Int, clip: Int, key: String)] = []
        for c in 1...37 {
            let k = "L1:C\(c)"
            let hasRemote = (existingThumbs[k]?.isEmpty == false)
            if !hasRemote && directArenaThumbnails[k] == nil {
                targets.append((1, c, k))
            }
        }
        for c in 1...4 {
            let k = "L2:C\(c)"
            let hasRemote = (existingThumbs[k]?.isEmpty == false)
            if !hasRemote && directArenaThumbnails[k] == nil {
                targets.append((2, c, k))
            }
        }
        guard !targets.isEmpty else { return }

        arenaPrefetchInFlight = true
        let primaryHost = profile.host.trimmingCharacters(in: .whitespacesAndNewlines)
        let arenaHost = (!primaryHost.isEmpty && primaryHost != "127.0.0.1" && primaryHost != "localhost") ? primaryHost : ConsoleDefaults.host

        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.arenaPrefetchInFlight = false }
            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = 3.0
            cfg.timeoutIntervalForResource = 5.0
            let sess = URLSession(configuration: cfg)
            defer { sess.invalidateAndCancel() }

            for item in targets {
                guard let url = URL(string: "http://\(arenaHost):8080/api/v1/composition/layers/\(item.layer)/clips/\(item.clip)/thumbnail") else { continue }
                if let (data, resp) = try? await sess.data(from: url),
                   let http = resp as? HTTPURLResponse,
                   (200...299).contains(http.statusCode),
                   data.count > 100 {
                    self.directArenaThumbnails[item.key] = data
                }
            }
        }
    }

    // MARK: - PVE Unified Gateway (SSE & State Overlay)

    private var activeGatewayClient: ShowroomGatewayClient? {
        if let c = gatewayClient { return c }
        let trimmed = gatewayURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme != nil, url.host != nil else { return nil }
        let c = ShowroomGatewayClient(baseURL: url)
        gatewayClient = c
        return c
    }

    func restartGateway() {
        gatewayTask?.cancel()
        gatewayClient = nil
        let trimmed = gatewayURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme != nil, url.host != nil else {
            gatewayOnline = false
            return
        }
        let gw = ShowroomGatewayClient(baseURL: url)
        gatewayClient = gw
        gatewayTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                do {
                    for try await snapshot in gw.events() {
                        if Task.isCancelled { return }
                        let wasTitanOK = self.useGatewayTitan
                        self.gatewayState = snapshot
                        self.gatewayOnline = true
                        if let b = snapshot.madrix?.blackout {
                            self.state?.devices?.madrix?.blackout = b
                        }
                        if let m = snapshot.madrix?.master {
                            self.state?.devices?.madrix?.master = Double(m)
                        }
                        self.applyGatewayLitOverlay()
                        self.syncColorsFromGateway()
                        self.syncOutletFromGateway()
                        if wasTitanOK && !self.useGatewayTitan && self.connectionStatus == .connected {
                            Task { [weak self] in
                                guard let self else { return }
                                if let fresh = try? await self.client.fetchState() {
                                    self.state = fresh
                                }
                            }
                        }
                    }
                    self.gatewayOnline = false
                } catch {
                    if Task.isCancelled { return }
                    self.gatewayOnline = false
                }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    func applyGatewayLitOverlay() {
        guard useGateway,
              let active = gatewayState?.titan?.activeUns,
              state?.modules["lighting"] != nil else { return }
        let activeSet = Set(active)
        var lit = state?.modules["lighting"]?.lit ?? [:]
        var changed = false
        for (idx, un) in Self.lightingIdxToTitanUn {
            let key = "0:\(idx)"
            let newVal = activeSet.contains(un)
            if (lit[key] ?? false) != newVal {
                lit[key] = newVal
                changed = true
            }
        }
        if changed {
            state?.modules["lighting"]?.lit = lit
        }
    }

    private func syncColorsFromGateway(force: Bool = false) {
        guard force || Date().timeIntervalSince(lastLocalMembraneColorEdit) > 2.0,
              let srgbw = gatewayState?.madrix?.srgbw, srgbw.count == 4 else { return }
        let r = max(0, min(255, srgbw[0]))
        let g = max(0, min(255, srgbw[1]))
        let b = max(0, min(255, srgbw[2]))
        let w = max(0, min(255, srgbw[3]))
        if madrixRed != r { madrixRed = r }
        if madrixGreen != g { madrixGreen = g }
        if madrixBlue != b { madrixBlue = b }
        if madrixWhite != w { madrixWhite = w }
    }

    // MARK: - Air Outlet & Cabin HC Strip (Group 21410: dian 21409 + dengdai 21411)

    @Published var outletTarget: String = "all"       // "all" | "dian" | "dengdai"
    @Published var outletRed: Int = 255
    @Published var outletGreen: Int = 52
    @Published var outletBlue: Int = 0
    @Published var outletBrightness: Double = 100
    @Published var outletFxDmx: Double = 0
    @Published var outletSpeedPct: Double = 25
    @Published var syncHallOutlet: Bool = false

    private func syncOutletFromGateway(force: Bool = false) {
        guard force || Date().timeIntervalSince(lastLocalOutletEdit) > 2.0,
              let o = gatewayState?.outlet else { return }
        if let t = o.target, !t.isEmpty, outletTarget != t { outletTarget = t }
        if let rgb = o.rgb, rgb.count == 3 {
            let r = max(0, min(255, rgb[0]))
            let g = max(0, min(255, rgb[1]))
            let b = max(0, min(255, rgb[2]))
            if outletRed != r { outletRed = r }
            if outletGreen != g { outletGreen = g }
            if outletBlue != b { outletBlue = b }
        }
        if let br = o.brightness {
            let d = Double(max(0, min(100, br)))
            if outletBrightness != d { outletBrightness = d }
        }
        if let fx = o.fxDmx {
            let d = Double(max(0, min(255, fx)))
            if outletFxDmx != d { outletFxDmx = d }
        }
        if let sp = o.speedPct {
            let d = Double(max(0, min(100, sp)))
            if outletSpeedPct != d { outletSpeedPct = d }
        }
        if let sync = o.syncWithHall, syncHallOutlet != sync {
            syncHallOutlet = sync
        }
    }

    func setOutletPower(on: Bool) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        lastLocalOutletEdit = Date()
        if connectionStatus == .demo {
            showToast(on ? "出风口灯光已开启" : "出风口灯光已关闭")
            return
        }
        if useGateway, let gw = activeGatewayClient {
            Task {
                do {
                    try await gw.post("/titan/outlet", ["on": on])
                    showToast(on ? "出风口灯光已开启" : "出风口灯光已关闭")
                } catch {
                    showToast(error.localizedDescription, isError: true)
                }
            }
        } else {
            pressButton(module: .lighting, page: 0, idx: 88)
        }
    }

    func resetOutletWarmDefault() {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        lastLocalOutletEdit = Date()
        outletRed = 255; outletGreen = 52; outletBlue = 0
        outletFxDmx = 0; outletBrightness = 100
        if connectionStatus == .demo {
            showToast("出风口已恢复默认琥珀暖光")
            return
        }
        guard useGateway, let gw = activeGatewayClient else {
            pressButton(module: .lighting, page: 0, idx: 88)
            return
        }
        Task {
            do {
                try await gw.post("/titan/outlet", ["resetDefault": true])
                showToast("出风口已恢复默认琥珀暖光与原配律动")
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    func applyOutletColor(r: Int, g: Int, b: Int, keepFx: Bool = false) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let cr = max(0, min(255, r))
        let cg = max(0, min(255, g))
        let cb = max(0, min(255, b))
        outletRed = cr; outletGreen = cg; outletBlue = cb
        if !keepFx { outletFxDmx = 0 }
        lastLocalOutletEdit = Date()
        if connectionStatus == .demo { return }
        guard useGateway, let gw = activeGatewayClient else {
            showToast("出风口调色需连接 PVE 统一网关", isError: true)
            return
        }
        let target = outletTarget
        let fx = keepFx ? Int(outletFxDmx) : 0
        let br = Int(outletBrightness)
        let sp = Int(outletSpeedPct)
        Task {
            do {
                try await gw.post("/titan/outlet", [
                    "on": true,
                    "target": target,
                    "rgb": [cr, cg, cb],
                    "fxDmx": fx,
                    "speedPct": sp,
                    "brightness": br
                ])
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    func applyOutletFX(fxDmx: Int, speedPct: Int? = nil) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let fx = max(0, min(255, fxDmx))
        outletFxDmx = Double(fx)
        if let speedPct {
            outletSpeedPct = Double(max(0, min(100, speedPct)))
        }
        lastLocalOutletEdit = Date()
        if connectionStatus == .demo { return }
        guard useGateway, let gw = activeGatewayClient else {
            showToast("出风口动效需连接 PVE 统一网关", isError: true)
            return
        }
        let target = outletTarget
        let rgb = [outletRed, outletGreen, outletBlue]
        let br = Int(outletBrightness)
        let sp = Int(outletSpeedPct)
        Task {
            do {
                try await gw.post("/titan/outlet", [
                    "on": true,
                    "target": target,
                    "rgb": rgb,
                    "fxDmx": fx,
                    "speedPct": sp,
                    "brightness": br
                ])
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    func updateOutletParams(brightness: Int? = nil, speedPct: Int? = nil, syncWithHall: Bool? = nil) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        lastLocalOutletEdit = Date()
        var body: [String: Any] = ["target": outletTarget]
        if let brightness {
            let b = max(0, min(100, brightness))
            outletBrightness = Double(b)
            body["brightness"] = b
            body["on"] = true
        }
        if let speedPct {
            let s = max(0, min(100, speedPct))
            outletSpeedPct = Double(s)
            body["speedPct"] = s
            body["on"] = true
        }
        if let syncWithHall {
            syncHallOutlet = syncWithHall
            body["syncWithHall"] = syncWithHall
        }
        if connectionStatus == .demo { return }
        guard useGateway, let gw = activeGatewayClient else { return }
        Task {
            do {
                try await gw.post("/titan/outlet", body)
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - Startup Bootstrap

    /// 冷启动连接策略：
    /// 1. 用短超时依次直连当前配置 + 已保存配置（除 localhost）；
    /// 2. 全部失败才回落到 /24 网段扫描。
    private func bootstrapConnection() async {
        guard connectionStatus != .demo else { return }
        connectionStatus = .connecting

        var candidates: [ServerProfile] = [profile]
        for p in savedProfiles where p.host != "127.0.0.1" && p.host != "localhost" {
            if !candidates.contains(where: { $0.host == p.host && $0.port == p.port }) {
                candidates.append(p)
            }
        }

        for candidate in candidates {
            let probeClient = ConsoleAPIClient(profile: candidate, requestTimeout: 2.5)
            do {
                let fetched = try await probeClient.fetchState()
                guard connectionStatus == .connecting else { return } // 期间用户已手动操作（演示/手动连接）
                if candidate != profile { profile = candidate }
                client = ConsoleAPIClient(profile: candidate)
                isManualDisconnect = false
                state = fetched
                applyGatewayLitOverlay()
                connectionStatus = .connected
                openWebSocket()
                showToast("已连接至 \(candidate.host):\(candidate.port)")
                return
            } catch APIError.unauthorized {
                guard connectionStatus == .connecting else { return }
                if candidate != profile { profile = candidate }
                client = ConsoleAPIClient(profile: candidate)
                connectionStatus = .needsLogin
                return
            } catch {
                continue
            }
        }

        guard connectionStatus == .connecting else { return }
        connectionStatus = .disconnected
        scanLAN(autoConnect: true)
    }

    // MARK: - LAN Auto-Discovery

    func scanLAN(autoConnect: Bool = true, port: Int? = nil) {
        let targetPort = port ?? (profile.port > 0 ? profile.port : 8338)
        let priority = [profile.host] + savedProfiles.map(\.host)
        discovery.scanLAN(port: targetPort, priorityHosts: priority) { [weak self] first in
            Task { @MainActor [weak self] in
                guard let self, autoConnect else { return }
                // Only auto-connect if not already connected or in demo mode
                if self.connectionStatus != .connected && self.connectionStatus != .demo {
                    self.connectToDiscovered(first)
                }
            }
        }
    }

    func connectToDiscovered(_ server: DiscoveredServer) {
        // 已有同地址配置时沿用用户自己的名称 / HTTPS 设置，不用扫描结果覆盖
        if profile.host == server.host && profile.port == server.port {
            connect()
            return
        }
        if let existing = savedProfiles.first(where: { $0.host == server.host && $0.port == server.port }) {
            profile = existing
            connect()
            return
        }
        let newProfile = ServerProfile(
            name: "展厅控台 (\(server.host))",
            host: server.host,
            port: server.port,
            useHTTPS: false
        )
        profile = newProfile
        savedProfiles.insert(newProfile, at: 0)
        connect()
    }

    // MARK: - Persistence

    private func saveProfile() {
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: Self.profileKey)
        }
    }

    private func saveProfilesList() {
        if let data = try? JSONEncoder().encode(savedProfiles) {
            UserDefaults.standard.set(data, forKey: Self.profilesListKey)
        }
    }

    func saveCurrentProfileToPresets() {
        if let idx = savedProfiles.firstIndex(where: { $0.host == profile.host && $0.port == profile.port }) {
            savedProfiles[idx] = profile
        } else {
            savedProfiles.insert(profile, at: 0)
        }
        showToast("已保存服务器配置")
    }

    func selectPreset(_ preset: ServerProfile) {
        profile = preset
        connect()
    }

    // MARK: - Toast

    func showToast(_ message: String, isError: Bool = false) {
        toastTask?.cancel()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            toast = ToastNotice(message: message, isError: isError)
        }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                toast = nil
            }
        }
    }

    // MARK: - Demo Mode

    func enterDemoMode() {
        disconnect(keepState: false)
        state = ConsoleState.demo()
        connectionStatus = .demo
        if !ha.status.isOnline {
            ha.enterDemoMode()
        }
        showToast("已进入展厅演示模式（所有操作本地模拟）")
    }

    // MARK: - Connection & WebSocket

    func connect() {
        isManualDisconnect = false
        reconnectTask?.cancel()
        closeWebSocket()
        client = ConsoleAPIClient(profile: profile)
        connectionStatus = .connecting

        Task {
            do {
                let fetched = try await client.fetchState()
                self.state = fetched
                self.applyGatewayLitOverlay()
                self.connectionStatus = .connected
                self.openWebSocket()
                self.showToast("已连接至 \(profile.host):\(profile.port)")
            } catch APIError.unauthorized {
                self.connectionStatus = .needsLogin
            } catch {
                self.connectionStatus = .error("连接失败")
                self.showToast(error.localizedDescription, isError: true)
            }
        }
    }

    func disconnect(keepState: Bool = true) {
        isManualDisconnect = true
        reconnectTask?.cancel()
        closeWebSocket()
        connectionStatus = .disconnected
        if !keepState {
            state = nil
        }
    }

    func login(account: String, password: String) async throws {
        try await client.login(account: account, password: password)
        let fetched = try await client.fetchState()
        self.state = fetched
        self.applyGatewayLitOverlay()
        self.connectionStatus = .connected
        self.openWebSocket()
        self.showToast("登录成功")
    }

    func logout() {
        Task {
            await client.logout()
            disconnect(keepState: false)
            connectionStatus = .needsLogin
            showToast("已退出登录")
        }
    }

    private func closeWebSocket() {
        wsTask?.cancel(with: .goingAway, reason: nil)
        wsTask = nil
    }

    private func openWebSocket() {
        closeWebSocket()
        guard let task = try? client.makeWebSocketTask() else { return }
        wsTask = task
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
                        self.handleWSMessage(text)
                    case .data(let data):
                        if let text = String(data: data, encoding: .utf8) {
                            self.handleWSMessage(text)
                        }
                    @unknown default:
                        break
                    }
                    self.receiveLoop(for: task)
                case .failure:
                    if !self.isManualDisconnect && self.connectionStatus != .demo {
                        self.connectionStatus = .connecting
                        self.scheduleReconnect()
                    }
                }
            }
        }
    }

    private func scheduleReconnect() {
        reconnectTask?.cancel()
        reconnectTask = Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled, !isManualDisconnect, connectionStatus != .demo else { return }
            do {
                let fetched = try await client.fetchState()
                self.state = fetched
                self.applyGatewayLitOverlay()
                self.connectionStatus = .connected
                self.openWebSocket()
            } catch APIError.unauthorized {
                self.connectionStatus = .needsLogin
            } catch {
                self.scheduleReconnect()
            }
        }
    }

    private func handleWSMessage(_ text: String) {
        guard let data = text.data(using: .utf8) else { return }
        // 先只解 type，再按类型单独解码：某一类消息的字段契约不匹配时，不会连带丢弃其它消息
        struct TypeOnly: Decodable { let type: String? }
        struct StateMsg: Decodable { let state: ConsoleState? }
        struct TransportMsg: Decodable { let t: TransportState? }
        struct SequenceMsg: Decodable { let seq: SequenceState? }
        struct ErrorMsg: Decodable { let error: String? }
        struct MediaMsg: Decodable {
            let madrixPlaces: [String: MadrixPlaceThumb]?
            let arenaThumbs: [String: String]?
        }

        let decoder = JSONDecoder()
        guard let head = try? decoder.decode(TypeOnly.self, from: data) else { return }

        do {
            switch head.type {
            case "state":
                guard var s = try decoder.decode(StateMsg.self, from: data).state else { return }
                // 新版后端在增量广播里剥离了缩略图（单独走 media 消息），沿用本地已有的图，避免缩略图闪烁消失
                if s.devices?.madrix != nil, s.devices?.madrix?.places == nil {
                    s.devices?.madrix?.places = self.state?.devices?.madrix?.places
                }
                if s.devices?.arena != nil, s.devices?.arena?.thumbs == nil {
                    s.devices?.arena?.thumbs = self.state?.devices?.arena?.thumbs
                }
                self.state = s
                self.applyGatewayLitOverlay()
                if self.connectionStatus != .connected {
                    self.connectionStatus = .connected
                }
            case "media":
                let m = try decoder.decode(MediaMsg.self, from: data)
                if let places = m.madrixPlaces { self.state?.devices?.madrix?.places = places }
                if let thumbs = m.arenaThumbs { self.state?.devices?.arena?.thumbs = thumbs }
            case "transport":
                if let t = try decoder.decode(TransportMsg.self, from: data).t {
                    let wasPlaying = self.state?.transport?.playing == true
                    self.state?.transport = t
                    if !wasPlaying && t.playing == true && (madrixRed != 255 || madrixGreen != 255 || madrixBlue != 255 || madrixWhite != 255) {
                        setMadrixColor(r: 255, g: 255, b: 255, w: 255)
                    }
                }
            case "sequence":
                self.state?.seq = try decoder.decode(SequenceMsg.self, from: data).seq
            case "error":
                if let err = try decoder.decode(ErrorMsg.self, from: data).error {
                    self.showToast(err, isError: true)
                }
            default:
                break
            }
        } catch {
            #if DEBUG
            print("[WS] 解码 \(head.type ?? "?") 消息失败：\(error)")
            #endif
        }
    }

    // MARK: - Console Actions

    func pressButton(module: ConsoleModule, page: Int, idx: Int, press: String = "down") {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.impactOccurred()

        if connectionStatus == .demo {
            handleDemoPress(module: module, page: page, idx: idx)
            return
        }

        Task {
            if useGateway, module == .lighting, page == 0, let un = Self.lightingIdxToTitanUn[idx], let gw = activeGatewayClient {
                if press != "down" { return }
                let gate: String = {
                    guard let mod = state?.moduleState(for: .lighting),
                          page < mod.pages.count,
                          idx < mod.pages[page].buttons.count else { return "toggle" }
                    return mod.pages[page].buttons[idx].midi?.gate ?? "toggle"
                }()
                let isActive = gatewayState?.titan?.activeUns?.contains(un) == true
                do {
                    if gate == "flash" {
                        try await gw.post("/titan/playback", ["un": un, "on": true])
                        try? await Task.sleep(nanoseconds: 150_000_000)
                        if !Self.protectedTitanUns.contains(un) {
                            try await gw.post("/titan/playback", ["un": un, "on": false])
                        }
                    } else if isActive {
                        if Self.protectedTitanUns.contains(un) {
                            showToast("该通道受保护（屏幕亮度 / 开场秀），不能关闭")
                            return
                        }
                        try await gw.post("/titan/playback", ["un": un, "on": false])
                    } else {
                        try await gw.post("/titan/playback", ["un": un, "on": true])
                    }
                } catch {
                    showToast(error.localizedDescription, isError: true)
                }
                return
            }

            do {
                // 灯膜处于黑场（例如刚执行过一键全关）时，点光效前先解除黑场，否则天幕不出光
                if module == .madrix, press == "down", state?.devices?.madrix?.blackout == true {
                    try? await client.sendAction("madrixFader", payload: ["type": "blackout", "value": false])
                    state?.devices?.madrix?.blackout = false
                }
                let isFlash: Bool = {
                    guard module == .lighting,
                          let mod = state?.moduleState(for: .lighting),
                          page < mod.pages.count,
                          idx < mod.pages[page].buttons.count else { return false }
                    return mod.pages[page].buttons[idx].midi?.gate == "flash"
                }()

                try await client.sendAction("pressButton", payload: [
                    "module": module.rawValue,
                    "page": page,
                    "idx": idx,
                    "press": press
                ])

                // 对 gate="flash" 的脉冲按键（如第 2 页调色盘/清选/释放），自动补发 up 释放，避免按键卡死在按下态
                if isFlash && press == "down" {
                    try? await Task.sleep(nanoseconds: 80_000_000)
                    try? await client.sendAction("pressButton", payload: [
                        "module": module.rawValue,
                        "page": page,
                        "idx": idx,
                        "press": "up"
                    ])
                }
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    /// 绝不能被「一键全关」关掉的灯光键：屏幕亮度开关（CC 88）控制大屏图层 1 不透明度，
    /// 关掉后大屏持续黑屏，且该键在日常界面已隐藏无法恢复。
    private func isProtectedLightingKey(_ btn: ButtonItem) -> Bool {
        if btn.name.contains("屏幕亮度") { return true }
        if let midi = btn.midi, (midi.type ?? "cc") == "cc", midi.value == 88 { return true }
        return false
    }

    /// 灯光一键全关：对后端记录为「亮」的每个键单独发一次关闭。
    /// - 切换键：再按一次 → 后端把 lit 置为 false 并发 CC=0（与手动关灯完全同一路径）；
    /// - 脉冲键：发 up 释放。
    /// 老虎控台按数值判定（127=开 / 0=关），CC=0 幂等，即使状态与现场不一致也不会把灯打开。
    @discardableResult
    private func turnOffLitLightingKeys() async throws -> Int {
        // 先拉一次最新状态：本地状态若滞后，可能把后端已熄灭的切换键反向切亮
        let fresh = (try? await client.fetchState()) ?? state
        guard let mod = fresh?.moduleState(for: .lighting) else { return 0 }
        let litKeys = (mod.lit ?? [:]).filter { $0.value }.map(\.key).sorted()
        var closed = 0
        for key in litKeys {
            let parts = key.split(separator: ":").compactMap { Int($0) }
            guard parts.count == 2, parts[0] < mod.pages.count, parts[1] < mod.pages[parts[0]].buttons.count else { continue }
            let btn = mod.pages[parts[0]].buttons[parts[1]]
            if isProtectedLightingKey(btn) { continue }
            let gate = btn.midi?.gate ?? "flash"
            try await client.sendAction("pressButton", payload: [
                "module": ConsoleModule.lighting.rawValue,
                "page": parts[0],
                "idx": parts[1],
                "press": gate == "toggle" ? "down" : "up"
            ])
            closed += 1
        }
        return closed
    }

    func allOff(module: ConsoleModule) {
        let impact = UINotificationFeedbackGenerator()
        impact.notificationOccurred(.warning)

        if connectionStatus == .demo {
            state?.modules[module.rawValue]?.lit = [:]
            showToast("\(module.shortTitle) 已全部关闭")
            return
        }

        Task {
            do {
                if module == .lighting, useGateway, let gw = activeGatewayClient {
                    let mappedUns = Set(Self.lightingIdxToTitanUn.values)
                    let active = gatewayState?.titan?.activeUns ?? []
                    for un in active where mappedUns.contains(un) && !Self.protectedTitanUns.contains(un) {
                        try await gw.post("/titan/playback", ["un": un, "on": false])
                    }
                    _ = try? await turnOffLitLightingKeys()
                    showToast("\(module.shortTitle) 已执行一键全关")
                    return
                }
                if module == .arena, useGateway, let gw = activeGatewayClient {
                    try await gw.post("/companion/press", ["key": "arena.clear_all"])
                    try await client.sendAction("allOff", payload: ["module": module.rawValue])
                    showToast("\(module.shortTitle) 已执行一键全关")
                    return
                }

                if module == .lighting {
                    // 灯光不走后端 allOff（旧版对切换键会再发 127，反而开灯）
                    try await turnOffLitLightingKeys()
                } else {
                    // 灯膜 / 大屏：线上旧版后端 allOff 只清界面高亮，这里先直接关真实硬件
                    if module == .madrix, state?.devices?.madrix?.connected == true {
                        try await client.sendAction("madrixFader", payload: ["type": "blackout", "value": true])
                        state?.devices?.madrix?.blackout = true
                    } else if module == .arena {
                        _ = await clearArenaLayersDirect()
                    }
                    try await client.sendAction("allOff", payload: ["module": module.rawValue])
                }
                showToast("\(module.shortTitle) 已执行一键全关")
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    /// 顶栏「一键全关」：停掉正在跑的时序和开场秀，并关闭灯光回路（含雾机）、灯膜天幕、大屏影像。
    func allOffEverything() {
        let impact = UINotificationFeedbackGenerator()
        impact.notificationOccurred(.warning)

        if connectionStatus == .demo {
            for m in [ConsoleModule.lighting, .madrix, .arena, .timecode] {
                state?.modules[m.rawValue]?.lit = [:]
            }
            state?.seq = nil
            state?.transport?.playing = false
            state?.transport?.position = 0
            showToast("展厅设备已全部关闭")
            return
        }

        Task {
            var failures: [String] = []
            // 1. 先停时序，否则它会在全关后继续点亮下一步
            if state?.seq?.isRunning == true {
                do { try await client.sendAction("aiSeqStop") } catch { failures.append("时序") }
            }
            // 2. 停开场秀音乐 + MTC（新版后端 allOff(timecode) 会真正停播，旧版由 stopShowPlayback 兜底）
            if state?.transport?.playing == true {
                await stopShowPlayback()
            }
            if useGateway, let gw = activeGatewayClient {
                state?.transport?.playing = false
                state?.transport?.position = 0
                do {
                    try await gw.post("/macro", ["key": "hall.all_off"])
                    state?.devices?.madrix?.blackout = true
                } catch {
                    failures.append("总控宏")
                }
                let modules: [ConsoleModule] = [.madrix, .arena, .timecode]
                for m in modules {
                    do {
                        try await client.sendAction("allOff", payload: ["module": m.rawValue])
                    } catch {
                        failures.append(m.shortTitle)
                    }
                }
                if failures.isEmpty {
                    showToast("已一键关闭展厅全部设备")
                } else {
                    showToast("部分设备关闭失败：\(failures.joined(separator: "、"))", isError: true)
                }
                return
            }
            // 3. 灯光：逐个关闭亮着的键（发 CC=0），不走后端 allOff（旧版对切换键会再发 127 = 反而开灯）
            do {
                _ = try await turnOffLitLightingKeys()
            } catch {
                failures.append(ConsoleModule.lighting.shortTitle)
            }
            // 4. 灯膜：直接下发 MADRIX 黑场（线上旧版后端的 allOff(madrix) 只清界面高亮，不关硬件）
            if state?.devices?.madrix?.connected == true {
                do {
                    try await client.sendAction("madrixFader", payload: ["type": "blackout", "value": true])
                    state?.devices?.madrix?.blackout = true
                } catch {
                    failures.append(ConsoleModule.madrix.shortTitle)
                }
            }
            // 5. 大屏：直连 Arena 清空正在播放的图层（同上，旧版后端不会真正清屏）
            if !(await clearArenaLayersDirect()) {
                failures.append(ConsoleModule.arena.shortTitle)
            }
            // 6. 其余模块一键全关：同步后端点亮状态（新版后端还会自行下发黑场 / 清屏 / 停时间码）
            let modules: [ConsoleModule] = [.madrix, .arena, .timecode]
            for m in modules {
                do {
                    try await client.sendAction("allOff", payload: ["module": m.rawValue])
                } catch {
                    failures.append(m.shortTitle)
                }
            }
            if failures.isEmpty {
                showToast("已一键关闭展厅全部设备")
            } else {
                showToast("部分设备关闭失败：\(failures.joined(separator: "、"))", isError: true)
            }
        }
    }

    /// 直连 Resolume Arena REST，清空所有正在播放的图层（等同 Arena 里点图层「X」清除）。
    /// 不改 Master / 图层不透明度，之后再点任意大屏内容即可正常出画。
    private func clearArenaLayersDirect() async -> Bool {
        let host = profile.host
        let port = state?.settings?.arena?.port ?? 8080
        let base = "http://\(host):\(port)/api/v1"

        // 读取当前合成，找出有在播 clip 的图层；读取失败则按图层 1–5 全部清一遍
        var layersToClear: [Int] = []
        var layerCount = 5
        if let url = URL(string: "\(base)/composition") {
            var req = URLRequest(url: url)
            req.timeoutInterval = 3
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse, http.statusCode == 200,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let layers = json["layers"] as? [[String: Any]] {
                layerCount = layers.count
                for (i, layer) in layers.enumerated() {
                    let clips = layer["clips"] as? [[String: Any]] ?? []
                    let playing = clips.contains { clip in
                        let v = (clip["connected"] as? [String: Any])?["value"] as? String ?? ""
                        return v.hasPrefix("Connected")
                    }
                    if playing { layersToClear.append(i + 1) }
                }
            }
        }
        if layersToClear.isEmpty { layersToClear = Array(1...max(1, layerCount)) }

        var allOK = true
        for layer in layersToClear {
            guard let url = URL(string: "\(base)/composition/layers/\(layer)/clear") else { continue }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 3
            let ok: Bool
            if let (_, resp) = try? await URLSession.shared.data(for: req), let http = resp as? HTTPURLResponse {
                ok = (200..<300).contains(http.statusCode)
            } else {
                ok = false
            }
            if !ok { allOK = false }
        }
        return allOK
    }

    /// 停止开场秀（供 UI 停止按钮调用）：先回零归位 MTC 让 Cue List 80 释放中段闪烁射灯，再停止音频与烟雾。
    func stopOpeningShow() {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UINotificationFeedbackGenerator()
        impact.notificationOccurred(.warning)
        if connectionStatus == .demo {
            state?.transport?.playing = false
            state?.transport?.position = 0
            showToast("已停止开场秀")
            return
        }
        state?.transport?.playing = false
        state?.transport?.position = 0
        Task {
            await stopShowPlayback()
            showToast("已停止开场秀并释放中段灯效")
        }
    }

    /// 停止开场秀底层实现：走网关 `/opening-show` stop；直连回退时先 seek(0) 保持 180ms MTC 归位，再 stop/pause 并清除控台编程器。
    private func stopShowPlayback() async {
        if useGateway, let gw = activeGatewayClient {
            try? await gw.post("/opening-show", ["action": "stop"])
            return
        }
        try? await client.sendAction("transport", payload: ["cmd": "seek", "data": ["pos": 0, "position": 0]])
        try? await Task.sleep(nanoseconds: 180_000_000)
        try? await client.sendAction("transport", payload: ["cmd": "stop", "data": [String: Any]()])
        try? await client.sendAction("transport", payload: ["cmd": "pause", "data": [String: Any]()])
        // 清除老虎控台 Programmer（Page 1 idx 98 = 清除选中 / Macro CLEAR）
        try? await client.sendAction("pressButton", payload: [
            "module": ConsoleModule.lighting.rawValue, "page": 1, "idx": 98, "press": "down"
        ])
        try? await Task.sleep(nanoseconds: 80_000_000)
        try? await client.sendAction("pressButton", payload: [
            "module": ConsoleModule.lighting.rawValue, "page": 1, "idx": 98, "press": "up"
        ])
    }

    func setPage(module: ConsoleModule, page: Int) {
        if connectionStatus == .demo {
            state?.modules[module.rawValue]?.currentPage = page
            return
        }
        Task {
            do {
                try await client.sendAction("setPage", payload: [
                    "module": module.rawValue,
                    "page": page
                ])
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    func managePages(module: ConsoleModule, action: String, page: Int? = nil, name: String? = nil) {
        if connectionStatus == .demo {
            if action == "add", var mod = state?.modules[module.rawValue] {
                let nextIdx = mod.pages.count
                let count = mod.rows * mod.cols
                let newBtns = (0..<count).map { ButtonItem(id: nextIdx * count + $0, name: "", color: "#000000") }
                mod.pages.append(PageState(name: name ?? "页面 \(nextIdx + 1)", buttons: newBtns))
                mod.currentPage = nextIdx
                state?.modules[module.rawValue] = mod
                showToast("已新增页面")
            }
            return
        }
        var payload: [String: Any] = ["module": module.rawValue, "action": action]
        if let page { payload["page"] = page }
        if let name { payload["name"] = name }
        Task {
            do {
                try await client.sendAction("pages", payload: payload)
                showToast("页面已更新")
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    func editButton(module: ConsoleModule, page: Int, idx: Int, patch: [String: Any]) {
        if connectionStatus == .demo {
            if var mod = state?.modules[module.rawValue],
               page < mod.pages.count,
               idx < mod.pages[page].buttons.count {
                if let name = patch["name"] as? String { mod.pages[page].buttons[idx].name = name }
                if let color = patch["color"] as? String { mod.pages[page].buttons[idx].color = color }
                if let comment = patch["comment"] as? String { mod.pages[page].buttons[idx].comment = comment }
                if let code = patch["code"] as? String { mod.pages[page].buttons[idx].code = code }
                state?.modules[module.rawValue] = mod
                showToast("按键已保存（演示模式）")
            }
            return
        }

        Task {
            do {
                try await client.sendAction("editButton", payload: [
                    "module": module.rawValue,
                    "page": page,
                    "idx": idx,
                    "patch": patch
                ])
                showToast("按键配置已保存")
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - Madrix & Arena Faders & Direct RGBW Color

    @Published var madrixRed: Int = 255
    @Published var madrixGreen: Int = 255
    @Published var madrixBlue: Int = 255
    @Published var madrixWhite: Int = 255

    private var madrixColorHost: String {
        let cfgHost = state?.settings?.madrix?.host ?? ""
        if cfgHost.isEmpty || cfgHost == "127.0.0.1" || cfgHost == "localhost" {
            return profile.host
        }
        return cfgHost
    }

    private var madrixColorPort: Int {
        let p = state?.settings?.madrix?.port ?? 80
        return p > 0 ? p : 80
    }

    func fetchMadrixColor() {
        if useGateway {
            syncColorsFromGateway(force: true)
            return
        }
        guard connectionStatus == .connected else { return }
        let host = madrixColorHost
        let port = madrixColorPort
        Task {
            func getVal(_ cmd: String) async -> Int? {
                guard let url = URL(string: "http://\(host):\(port)/RemoteCommands/?\(cmd)") else { return nil }
                var req = URLRequest(url: url)
                req.timeoutInterval = 2.0
                guard let (data, resp) = try? await URLSession.shared.data(for: req),
                      let http = resp as? HTTPURLResponse, http.statusCode == 200,
                      let str = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                      let v = Int(str) else { return nil }
                return max(0, min(255, v))
            }
            async let r = getVal("GetOutputFilterRed")
            async let g = getVal("GetOutputFilterGreen")
            async let b = getVal("GetOutputFilterBlue")
            async let w = getVal("GetOutputFilterWhite")
            let (rv, gv, bv, wv) = await (r, g, b, w)
            if let rv { self.madrixRed = rv }
            if let gv { self.madrixGreen = gv }
            if let bv { self.madrixBlue = bv }
            if let wv { self.madrixWhite = wv }
        }
    }

    func setMadrixColor(r: Int, g: Int, b: Int, w: Int) {
        let cr = max(0, min(255, r))
        let cg = max(0, min(255, g))
        let cb = max(0, min(255, b))
        let cw = max(0, min(255, w))
        madrixRed = cr
        madrixGreen = cg
        madrixBlue = cb
        madrixWhite = cw
        lastLocalMembraneColorEdit = Date()

        if connectionStatus == .demo { return }

        if useGateway, let gw = activeGatewayClient {
            Task {
                try? await gw.post("/madrix/light", ["rgbw": [cr, cg, cb, cw]])
            }
            return
        }

        let host = madrixColorHost
        let port = madrixColorPort
        Task {
            // MADRIX 5.0 先设主输出 RGBW 滤镜再解锁 Deck A 滤镜（防止白光过渡闪白 + 防止老虎控台 DMX ch17..20 锁死通道）
            let query = "SetOutputFilterRed=\(cr)&SetOutputFilterGreen=\(cg)&SetOutputFilterBlue=\(cb)&SetOutputFilterWhite=\(cw)&SetStorageFilterRedDeckA=255&SetStorageFilterGreenDeckA=255&SetStorageFilterBlueDeckA=255&SetStorageFilterWhiteDeckA=255&SetSubmasterDeckA=255&SetFadeValue=0"
            guard let url = URL(string: "http://\(host):\(port)/RemoteCommands/?\(query)") else { return }
            var req = URLRequest(url: url)
            req.timeoutInterval = 2.0
            _ = try? await URLSession.shared.data(for: req)
        }
    }

    /// 全场联动调色：灯膜精确 RGBW + 可选同步大屏(直连 8080) + 可选同步控台最接近预设色
    @Published var syncHallMembrane: Bool = true
    @Published var syncHallFixtures: Bool = true
    @Published var syncHallScreen: Bool = true
    @Published var lastMatchedFixtureColorName: String = ""
    private var lastMatchedFixtureIdx: Int?

    func applyHallGlobalColor(r: Int, g: Int, b: Int, w: Int, finalCommit: Bool) {
        if syncHallMembrane {
            setMadrixColor(r: r, g: g, b: b, w: w)
        }
        if syncHallScreen {
            setArenaColorDirect(r: r, g: g, b: b)
        }
        if syncHallFixtures && finalCommit {
            triggerNearestGlobalFixtureColor(r: r, g: g, b: b)
        }
    }

    private var arenaColorizeParamID: Int64?
    private var arenaColorizeParamEndpoint: String = ""

    private func resolveArenaColorizeParamID(host: String, port: Int, forceRefresh: Bool = false) async -> Int64? {
        let endpoint = "\(host):\(port)"
        if !forceRefresh, arenaColorizeParamEndpoint == endpoint, let cached = arenaColorizeParamID {
            return cached
        }
        guard let url = URL(string: "http://\(host):\(port)/api/v1/composition/layers/1") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 2.0
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let video = json["video"] as? [String: Any],
              let effects = video["effects"] as? [[String: Any]] else {
            return nil
        }
        for ef in effects {
            let name = (ef["name"] as? String ?? "").lowercased()
            if name == "colorize",
               let params = ef["params"] as? [String: Any],
               let colorParam = params["Color"] as? [String: Any],
               let idNum = colorParam["id"] as? NSNumber {
                let id = idNum.int64Value
                arenaColorizeParamID = id
                arenaColorizeParamEndpoint = endpoint
                return id
            }
        }
        return nil
    }

    func setArenaColorDirect(r: Int, g: Int, b: Int) {
        if connectionStatus == .demo { return }
        let cr = max(0, min(255, r))
        let cg = max(0, min(255, g))
        let cb = max(0, min(255, b))
        if useGateway, let gw = activeGatewayClient {
            Task {
                if cr >= 250 && cg >= 250 && cb >= 250 {
                    try? await gw.post("/arena/control", ["reset": true])
                } else {
                    try? await gw.post("/arena/control", ["on": true, "rgb": [cr, cg, cb], "strength": 255])
                }
            }
            return
        }
        let host = profile.host
        let port = state?.settings?.arena?.port ?? 8080
        let hex = String(format: "#%02x%02x%02xff", cr, cg, cb)
        Task {
            guard var paramID = await resolveArenaColorizeParamID(host: host, port: port) else { return }
            func sendPut(id: Int64) async -> Bool {
                guard let url = URL(string: "http://\(host):\(port)/api/v1/parameter/by-id/\(id)") else { return false }
                var req = URLRequest(url: url)
                req.httpMethod = "PUT"
                req.timeoutInterval = 1.5
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.httpBody = try? JSONSerialization.data(withJSONObject: ["value": hex])
                guard let (_, resp) = try? await URLSession.shared.data(for: req),
                      let http = resp as? HTTPURLResponse else { return false }
                return (200..<300).contains(http.statusCode)
            }
            let ok = await sendPut(id: paramID)
            if !ok, let refreshedID = await resolveArenaColorizeParamID(host: host, port: port, forceRefresh: true) {
                paramID = refreshedID
                _ = await sendPut(id: paramID)
            }
        }
    }

    func setArenaColorDirect(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# \t\n\r"))
        guard cleaned.count >= 6, let val = UInt32(String(cleaned.prefix(6)), radix: 16) else { return }
        let r = Int((val >> 16) & 0xFF)
        let g = Int((val >> 8) & 0xFF)
        let b = Int(val & 0xFF)
        setArenaColorDirect(r: r, g: g, b: b)
    }

    /// 匹配老虎控台 14 色色卡（0..12 为彩色/白，13 为黑色；低亮度先归一化避免误判红/黑），
    /// 并分别驱动射灯 (idx 0..13) 与激光 (idx 40..53)，绝不调用含 MADRIX ch17..20 的「所有灯具」(idx 80..93)。
    private func matchTitanPaletteOffset(r: Int, g: Int, b: Int) -> (offset: Int, name: String) {
        let palette: [(offset: Int, name: String, r: Int, g: Int, b: Int)] = [
            (0, "白", 255, 255, 255),
            (1, "红", 255, 0, 0),
            (2, "绿", 0, 255, 0),
            (3, "蓝", 0, 0, 255),
            (4, "品红", 255, 0, 255),
            (5, "青", 0, 255, 255),
            (6, "黄", 255, 255, 0),
            (7, "玫红", 255, 0, 127),
            (8, "紫", 127, 0, 255),
            (9, "橙", 255, 127, 0),
            (10, "黄绿", 127, 255, 0),
            (11, "天蓝", 0, 127, 255),
            (12, "春绿", 0, 255, 127),
            (13, "黑色", 0, 0, 0),
        ]
        let maxC = max(r, max(g, b))
        if maxC <= 12 {
            return (13, "黑色")
        }
        let scale = 255.0 / Double(maxC)
        let nr = Int((Double(r) * scale).rounded())
        let ng = Int((Double(g) * scale).rounded())
        let nb = Int((Double(b) * scale).rounded())

        var best = palette[0]
        var bestDist = Int.max
        for item in palette.prefix(13) {
            let dr = nr - item.r
            let dg = ng - item.g
            let db = nb - item.b
            let dist = 2 * dr * dr + 4 * dg * dg + 3 * db * db
            if dist < bestDist {
                bestDist = dist
                best = item
            }
        }
        return (best.offset, best.name)
    }

    private func triggerNearestGlobalFixtureColor(r: Int, g: Int, b: Int) {
        let matched = matchTitanPaletteOffset(r: r, g: g, b: b)
        lastMatchedFixtureColorName = matched.name
        if lastMatchedFixtureIdx != matched.offset {
            lastMatchedFixtureIdx = matched.offset
            if useGateway, let gw = activeGatewayClient {
                Task {
                    try? await gw.post("/titan/color", ["group": "all", "rgb": [r, g, b], "fade": 0.35])
                }
            } else {
                // 直连 :8338 回退：分别发射灯 (0..13) 与激光 (40..53)，绝不发 80..93 避免覆盖 MADRIX ch17..20
                let offset = matched.offset
                Task {
                    pressButton(module: .lighting, page: 1, idx: offset)
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    pressButton(module: .lighting, page: 1, idx: 40 + offset)
                }
            }
        }
    }

    /// 互斥单选切换（用于雾机档位、低风档位等）：
    /// 点选未亮档位时，自动先关闭同组内其它已亮档位（及指定互斥键），再开启目标档位；
    /// 再点已亮档位则直接关闭它。
    func selectExclusiveLighting(page: Int, idx: Int, groupIndices: ClosedRange<Int>, alsoTurnOff: [Int] = []) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.impactOccurred()

        if useGateway, page == 0, let targetUn = Self.lightingIdxToTitanUn[idx], let gw = activeGatewayClient {
            let activeSet = Set(gatewayState?.titan?.activeUns ?? [])
            let targetIsLit = activeSet.contains(targetUn)
            Task {
                do {
                    if targetIsLit {
                        if !Self.protectedTitanUns.contains(targetUn) {
                            try await gw.post("/titan/playback", ["un": targetUn, "on": false])
                        }
                    } else if let fogLevel = Self.fogIdxToLevel[idx] {
                        for windUn in [138, 139] where activeSet.contains(windUn) {
                            try await gw.post("/titan/playback", ["un": windUn, "on": false])
                        }
                        try await gw.post("/fog/level", ["level": fogLevel])
                    } else {
                        var toRelease: [Int] = []
                        let candidates = Array(groupIndices) + alsoTurnOff
                        for otherIdx in candidates where otherIdx != idx && otherIdx != 96 {
                            if let otherUn = Self.lightingIdxToTitanUn[otherIdx],
                               activeSet.contains(otherUn),
                               !Self.protectedTitanUns.contains(otherUn),
                               !toRelease.contains(otherUn) {
                                toRelease.append(otherUn)
                            }
                        }
                        for offUn in toRelease {
                            try await gw.post("/titan/playback", ["un": offUn, "on": false])
                        }
                        try await gw.post("/titan/playback", ["un": targetUn, "on": true])
                    }
                } catch {
                    showToast(error.localizedDescription, isError: true)
                }
            }
            return
        }

        let mod = state?.moduleState(for: .lighting)
        let targetIsLit = mod?.isLit(page: page, idx: idx) == true

        if connectionStatus == .demo {
            guard var demoMod = state?.modules[ConsoleModule.lighting.rawValue] else { return }
            var lit = demoMod.lit ?? [:]
            for other in groupIndices where other != idx { lit["\(page):\(other)"] = false }
            for offIdx in alsoTurnOff { lit["\(page):\(offIdx)"] = false }
            lit["\(page):\(idx)"] = !targetIsLit
            demoMod.lit = lit
            state?.modules[ConsoleModule.lighting.rawValue] = demoMod
            return
        }

        // 先收集需要关闭的其它已亮按键
        var toTurnOff: [Int] = []
        if !targetIsLit {
            for other in groupIndices where other != idx {
                if mod?.isLit(page: page, idx: other) == true {
                    toTurnOff.append(other)
                }
            }
            for offIdx in alsoTurnOff where offIdx != idx {
                if mod?.isLit(page: page, idx: offIdx) == true && !toTurnOff.contains(offIdx) {
                    toTurnOff.append(offIdx)
                }
            }
        }

        Task {
            do {
                for offIdx in toTurnOff {
                    try await client.sendAction("pressButton", payload: [
                        "module": ConsoleModule.lighting.rawValue,
                        "page": page,
                        "idx": offIdx,
                        "press": "down"
                    ])
                    try? await Task.sleep(nanoseconds: 50_000_000)
                }
                try await client.sendAction("pressButton", payload: [
                    "module": ConsoleModule.lighting.rawValue,
                    "page": page,
                    "idx": idx,
                    "press": "down"
                ])
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    /// 一键停止烟雾：关闭所有已亮雾机档位与低风档位，并触发控台「烟机关」(0:96)
    func stopAllFog() {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UINotificationFeedbackGenerator()
        impact.notificationOccurred(.warning)

        if useGateway, let gw = activeGatewayClient {
            Task {
                do {
                    try await gw.post("/fog/level", ["level": 0])
                    showToast("已执行停止喷烟")
                } catch {
                    showToast(error.localizedDescription, isError: true)
                }
            }
            return
        }

        let mod = state?.moduleState(for: .lighting)
        if connectionStatus == .demo {
            guard var demoMod = state?.modules[ConsoleModule.lighting.rawValue] else { return }
            var lit = demoMod.lit ?? [:]
            for i in 90...98 { lit["0:\(i)"] = false }
            demoMod.lit = lit
            state?.modules[ConsoleModule.lighting.rawValue] = demoMod
            showToast("已停止喷烟与低风")
            return
        }

        var toTurnOff: [Int] = []
        for i in [90, 91, 92, 93, 94, 95, 97, 98] {
            if mod?.isLit(page: 0, idx: i) == true {
                toTurnOff.append(i)
            }
        }
        let needSmokeOff = mod?.isLit(page: 0, idx: 96) != true

        Task {
            do {
                for offIdx in toTurnOff {
                    try await client.sendAction("pressButton", payload: [
                        "module": ConsoleModule.lighting.rawValue,
                        "page": 0,
                        "idx": offIdx,
                        "press": "down"
                    ])
                    try? await Task.sleep(nanoseconds: 50_000_000)
                }
                if needSmokeOff {
                    try await client.sendAction("pressButton", payload: [
                        "module": ConsoleModule.lighting.rawValue,
                        "page": 0,
                        "idx": 96,
                        "press": "down"
                    ])
                }
                showToast("已执行停止喷烟")
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    /// 一键启动开场秀：先触发 HA「开场秀音源切换」场景，再清控台编程器、守护屏幕亮度开关、复位 MADRIX/Arena 滤镜，最后启动开场秀。
    func startOpeningShow() {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        madrixRed = 255; madrixGreen = 255; madrixBlue = 255; madrixWhite = 255
        lastLocalMembraneColorEdit = Date()
        lastMatchedFixtureIdx = nil
        lastMatchedFixtureColorName = ""

        if connectionStatus == .demo {
            pressButton(module: .timecode, page: 0, idx: 0)
            showToast("已切换音源、复位原色并启动开场秀")
            return
        }

        if useGateway, let gw = activeGatewayClient {
            Task {
                do {
                    try await gw.post("/opening-show", ["action": "play", "fromStart": true])
                    showToast("已切换音源、复位原色并启动开场秀")
                } catch {
                    showToast(error.localizedDescription, isError: true)
                }
            }
            return
        }

        // 直连 :8338 回退路径（仅当 CT 155 网关离线时由 iPad 直接触发 HA 音源切换）
        setMadrixColor(r: 255, g: 255, b: 255, w: 255)
        Task {
            let t0 = Date()
            _ = await ha.turnOnSwitch(entityId: Self.openingShowAudioSwitchEntityId)
            // 清编程器（Page 1 idx 98 = Macro CLEAR）
            try? await client.sendAction("pressButton", payload: [
                "module": ConsoleModule.lighting.rawValue, "page": 1, "idx": 98, "press": "down"
            ])
            try? await Task.sleep(nanoseconds: 80_000_000)
            try? await client.sendAction("pressButton", payload: [
                "module": ConsoleModule.lighting.rawValue, "page": 1, "idx": 98, "press": "up"
            ])
            // 确保屏幕亮度开关 (0:87) 开启
            if state?.moduleState(for: .lighting)?.isLit(page: 0, idx: 87) != true {
                try? await client.sendAction("pressButton", payload: [
                    "module": ConsoleModule.lighting.rawValue, "page": 0, "idx": 87, "press": "down"
                ])
            }
            let elapsed = Date().timeIntervalSince(t0)
            if elapsed < 0.85 {
                try? await Task.sleep(nanoseconds: UInt64((0.85 - elapsed) * 1_000_000_000))
            }
            pressButton(module: .timecode, page: 0, idx: 0)
            showToast("已切换音源、复位原色并启动开场秀")
        }
    }

    /// 激光系统调色状态（通过色轮 / HEX 自动匹配老虎控台第 2 页激光 14 色 idx 40..53）
    @Published var laserRed: Int = 255
    @Published var laserGreen: Int = 255
    @Published var laserBlue: Int = 255
    @Published var laserWhite: Int = 255
    @Published var lastMatchedLaserColorName: String = ""
    private var lastMatchedLaserIdx: Int?

    func applyLaserColor(r: Int, g: Int, b: Int, forceSend: Bool = false) {
        let cr = max(0, min(255, r))
        let cg = max(0, min(255, g))
        let cb = max(0, min(255, b))
        laserRed = cr
        laserGreen = cg
        laserBlue = cb

        let matched = matchTitanPaletteOffset(r: cr, g: cg, b: cb)
        let targetIdx = 40 + matched.offset
        lastMatchedLaserColorName = matched.offset == 13 ? "黑场" : matched.name
        if forceSend || lastMatchedLaserIdx != targetIdx {
            lastMatchedLaserIdx = targetIdx
            if useGateway, let gw = activeGatewayClient {
                Task {
                    try? await gw.post("/titan/color", ["group": "laser", "rgb": [cr, cg, cb], "fade": 0.3])
                }
            } else {
                pressButton(module: .lighting, page: 1, idx: targetIdx)
            }
        }
    }

    /// 射灯照明调色状态（通过色轮 / HEX 自动匹配老虎控台第 2 页射灯 14 色 idx 0..13）
    @Published var spotRed: Int = 255
    @Published var spotGreen: Int = 255
    @Published var spotBlue: Int = 255
    @Published var spotWhite: Int = 255
    @Published var lastMatchedSpotColorName: String = ""
    private var lastMatchedSpotIdx: Int?

    func applySpotlightColor(r: Int, g: Int, b: Int, forceSend: Bool = false) {
        let cr = max(0, min(255, r))
        let cg = max(0, min(255, g))
        let cb = max(0, min(255, b))
        spotRed = cr
        spotGreen = cg
        spotBlue = cb

        let matched = matchTitanPaletteOffset(r: cr, g: cg, b: cb)
        let targetIdx = matched.offset
        lastMatchedSpotColorName = matched.offset == 13 ? "黑场" : matched.name
        if forceSend || lastMatchedSpotIdx != targetIdx {
            lastMatchedSpotIdx = targetIdx
            if useGateway, let gw = activeGatewayClient {
                Task {
                    try? await gw.post("/titan/color", ["group": "spot", "rgb": [cr, cg, cb], "fade": 0.3])
                }
            } else {
                pressButton(module: .lighting, page: 1, idx: targetIdx)
            }
        }
    }

    func setMadrixFader(type: String, value: Any) {
        if connectionStatus == .demo {
            if type == "master", let v = value as? Double { state?.devices?.madrix?.master = v }
            if type == "master", let v = value as? Int { state?.devices?.madrix?.master = Double(v) }
            if type == "speed", let v = value as? Double { state?.devices?.madrix?.speed = v }
            if type == "blackout", let v = value as? Bool { state?.devices?.madrix?.blackout = v }
            return
        }
        if useGateway, let gw = activeGatewayClient {
            Task {
                do {
                    switch type {
                    case "master":
                        let v = (value as? Int) ?? Int((value as? Double) ?? 255)
                        state?.devices?.madrix?.master = Double(v)
                        try await gw.post("/madrix/light", ["brightness": max(0, min(255, v))])
                    case "speed":
                        let v = (value as? Double) ?? Double((value as? Int) ?? 1)
                        state?.devices?.madrix?.speed = v
                        try await gw.post("/madrix/light", ["speed": v])
                    case "blackout":
                        let b = (value as? Bool) ?? false
                        state?.devices?.madrix?.blackout = b
                        try await gw.post("/madrix/light", ["on": !b])
                    default:
                        try await client.sendAction("madrixFader", payload: ["type": type, "value": value])
                    }
                } catch {
                    showToast(error.localizedDescription, isError: true)
                }
            }
            return
        }
        Task {
            do {
                try await client.sendAction("madrixFader", payload: ["type": type, "value": value])
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - Unified Showroom High-Level Actions (Redesigned UI/UX)

    var isOpeningShowPlaying: Bool {
        gatewayState?.openingShow?.playing ?? state?.transport?.playing ?? false
    }

    var openingShowPosition: Double {
        gatewayState?.openingShow?.position ?? state?.transport?.position ?? 0
    }

    var openingShowDuration: Double {
        max(1, gatewayState?.openingShow?.duration ?? state?.transport?.duration ?? 206.4)
    }

    /// 手动触发一次 HA「开场秀音源切换」红外场景（不启动时间码）
    func switchOpeningShowAudioOnly() {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.impactOccurred()
        Task {
            let ok = await ha.turnOnSwitch(entityId: Self.openingShowAudioSwitchEntityId)
            showToast(ok ? "已发送红外指令：切换开场秀音源" : "音源切换发送失败，请检查 HA 连接", isError: !ok)
        }
    }

    func runShowroomMacro(_ key: String, toastMessage: String) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.impactOccurred()
        if connectionStatus == .demo {
            showToast(toastMessage)
            return
        }
        if useGateway, let gw = activeGatewayClient {
            Task {
                do {
                    try await gw.post("/macro", ["key": key])
                    showToast(toastMessage)
                } catch {
                    showToast(error.localizedDescription, isError: true)
                }
            }
            return
        }
        // Offline-gateway fallback
        switch key {
        case "fog.stop":
            stopAllFog()
        case "madrix.color_reset":
            setMadrixColor(r: 255, g: 255, b: 255, w: 255)
            showToast(toastMessage)
        case "arena.color_reset":
            resetArenaTint()
        default:
            showToast("网关离线，无法执行宏 \(key)", isError: true)
        }
    }

    /// 展厅快捷场景：迎宾全亮（灯膜纯白 S1P49 + 射灯全亮 + 大屏原色 + 解除全黑）
    func applyWelcomeBrightScene() {
        madrixRed = 255; madrixGreen = 255; madrixBlue = 255; madrixWhite = 255
        lastLocalMembraneColorEdit = Date()
        runShowroomMacro("hall.all_on", toastMessage: "已切换至：迎宾全亮模式")
    }

    /// 展厅快捷场景：全场三端原色纯白复位
    func resetHallAllColors() {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        madrixRed = 255; madrixGreen = 255; madrixBlue = 255; madrixWhite = 255
        lastLocalMembraneColorEdit = Date()
        lastMatchedFixtureIdx = nil
        lastMatchedFixtureColorName = "白"
        if connectionStatus == .demo {
            showToast("已复位全场原色纯白")
            return
        }
        if useGateway, let gw = activeGatewayClient {
            Task {
                do {
                    try await gw.post("/hall/sync-color", ["on": true, "reset": true, "brightness": 255])
                    showToast("已复位全场原色纯白")
                } catch {
                    showToast(error.localizedDescription, isError: true)
                }
            }
        } else {
            setMadrixColor(r: 255, g: 255, b: 255, w: 255)
            resetArenaTint()
            showToast("已复位灯膜与大屏原色")
        }
    }

    /// 激光批量开关（全开 = 开光总闸 + 20 路；全关 = laser.all_off 宏）
    func setAllLasers(on: Bool) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        if !on {
            runShowroomMacro("laser.all_off", toastMessage: "已关闭全部激光与动态效果")
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.impactOccurred()
        if connectionStatus == .demo {
            showToast("已开启全部 20 路激光")
            return
        }
        let allLaserUns = [66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 87, 88, 89, 90, 91, 92, 93]
        if useGateway, let gw = activeGatewayClient {
            Task {
                for un in allLaserUns {
                    try? await gw.post("/titan/playback", ["un": un, "on": true])
                }
                showToast("已开启全部 20 路激光")
            }
        } else {
            Task {
                let indices = [28] + Array(0...19)
                for idx in indices {
                    if state?.moduleState(for: .lighting)?.isLit(page: 0, idx: idx) != true {
                        try? await client.sendAction("pressButton", payload: [
                            "module": ConsoleModule.lighting.rawValue, "page": 0, "idx": idx, "press": "down"
                        ])
                        try? await Task.sleep(nanoseconds: 35_000_000)
                    }
                }
                showToast("已开启全部 20 路激光")
            }
        }
    }

    func turnOffLaserEffects() {
        runShowroomMacro("laser.fx_off", toastMessage: "已关闭激光动态效果")
    }

    /// 直接点选激光 14 色色卡（offset 0..13）
    func selectLaserPalette(offset: Int, name: String, rgb: [Int]) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .light)
        impact.impactOccurred()
        if rgb.count == 3 {
            laserRed = rgb[0]; laserGreen = rgb[1]; laserBlue = rgb[2]
        }
        lastMatchedLaserColorName = name
        lastMatchedLaserIdx = 40 + offset
        if connectionStatus == .demo { return }
        if useGateway, let gw = activeGatewayClient, offset < 13, rgb.count == 3 {
            Task {
                try? await gw.post("/titan/color", ["group": "laser", "rgb": rgb, "fade": 0.25])
            }
        } else {
            pressButton(module: .lighting, page: 1, idx: 40 + offset)
        }
    }

    /// 射灯批量开关（全开 = 射灯常白 + 10 路；全关 = spot.all_off 宏）
    func setAllSpotlights(on: Bool) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        if !on {
            runShowroomMacro("spot.all_off", toastMessage: "已关闭全部射灯")
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.impactOccurred()
        if connectionStatus == .demo {
            showToast("已开启全部 10 路射灯")
            return
        }
        let allSpotUns = [3] + Array(25...34)
        if useGateway, let gw = activeGatewayClient {
            Task {
                for un in allSpotUns {
                    try? await gw.post("/titan/playback", ["un": un, "on": true])
                }
                showToast("已开启全部 10 路射灯")
            }
        } else {
            Task {
                let indices = [85] + Array(70...79)
                for idx in indices {
                    if state?.moduleState(for: .lighting)?.isLit(page: 0, idx: idx) != true {
                        try? await client.sendAction("pressButton", payload: [
                            "module": ConsoleModule.lighting.rawValue, "page": 0, "idx": idx, "press": "down"
                        ])
                        try? await Task.sleep(nanoseconds: 35_000_000)
                    }
                }
                showToast("已开启全部 10 路射灯")
            }
        }
    }

    /// 直接点选射灯色彩或白光芯片（idx 0..13 常规色, 14 = RGBW 全芯, 15 = 纯白 W 芯片）
    func selectSpotlightPalette(idx: Int, name: String, rgb: [Int]?) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .light)
        impact.impactOccurred()
        lastMatchedSpotColorName = name
        lastMatchedSpotIdx = idx
        if let rgb, rgb.count == 3 {
            spotRed = rgb[0]; spotGreen = rgb[1]; spotBlue = rgb[2]
        }
        if connectionStatus == .demo { return }
        if useGateway, let gw = activeGatewayClient, let rgb, idx < 13 {
            Task {
                try? await gw.post("/titan/color", ["group": "spot", "rgb": rgb, "fade": 0.25])
            }
        } else {
            pressButton(module: .lighting, page: 1, idx: idx)
        }
    }

    /// 统一网关切换 MADRIX 天幕动态光效预设（如 S1P49）
    func selectMadrixPreset(_ presetKey: String, fallbackIdx: Int? = nil) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .light)
        impact.impactOccurred()
        state?.devices?.madrix?.blackout = false
        if connectionStatus == .demo {
            if let fallbackIdx { handleDemoPress(module: .madrix, page: 0, idx: fallbackIdx) }
            return
        }
        if useGateway, let gw = activeGatewayClient {
            Task {
                do {
                    try await gw.post("/madrix/light", ["on": true, "preset": presetKey])
                } catch {
                    showToast(error.localizedDescription, isError: true)
                }
            }
        } else if let fallbackIdx {
            pressButton(module: .madrix, page: 0, idx: fallbackIdx)
        }
    }

    /// 统一网关切换 Resolume Arena 大屏图层素材（Layer 1 或 Layer 2）
    func selectArenaClip(layer: Int, clip: Int, fallbackIdx: Int? = nil) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .light)
        impact.impactOccurred()
        if connectionStatus == .demo {
            if let fallbackIdx { handleDemoPress(module: .arena, page: 0, idx: fallbackIdx) }
            return
        }
        if useGateway, let gw = activeGatewayClient {
            let key = layer == 2 ? "clipL2" : "clipL1"
            Task {
                do {
                    try await gw.post("/arena/control", [key: clip])
                } catch {
                    showToast(error.localizedDescription, isError: true)
                }
            }
        } else if let fallbackIdx {
            pressButton(module: .arena, page: 0, idx: fallbackIdx)
        }
    }

    /// 清空大屏（layer == nil 清全部图层；layer == 1/2 清单层）
    func clearArenaScreen(layer: Int? = nil) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UINotificationFeedbackGenerator()
        impact.notificationOccurred(.warning)
        if connectionStatus == .demo {
            showToast(layer == nil ? "已清空大屏全部图层" : "已清空大屏 Layer \(layer!)")
            return
        }
        if useGateway, let gw = activeGatewayClient {
            Task {
                do {
                    if let layer {
                        try await gw.post("/arena/control", [layer == 2 ? "clipL2" : "clipL1": 0])
                        showToast("已清空大屏 Layer \(layer)")
                    } else {
                        try await gw.post("/arena/control", ["clearAll": true])
                        showToast("已清空大屏全部图层")
                    }
                } catch {
                    showToast(error.localizedDescription, isError: true)
                }
            }
        } else {
            Task {
                _ = await clearArenaLayersDirect()
                showToast("已清空大屏图层")
            }
        }
    }

    /// 大屏四层原色无染色复位（#fefefe00）
    func resetArenaTint() {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        if connectionStatus == .demo {
            showToast("大屏已恢复原色无染色")
            return
        }
        if useGateway, let gw = activeGatewayClient {
            Task {
                do {
                    try await gw.post("/arena/control", ["reset": true])
                    showToast("大屏已恢复原色无染色")
                } catch {
                    showToast(error.localizedDescription, isError: true)
                }
            }
        } else {
            setArenaColorDirect(r: 255, g: 255, b: 255)
            showToast("大屏已恢复原色")
        }
    }

    /// 直接设定雾机档位（0 / 5 / 10 / 15 / 20 / 50 / 100）
    func setFogLevelDirect(_ pct: Int) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        if pct <= 0 {
            stopAllFog()
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.impactOccurred()
        if connectionStatus == .demo {
            showToast("已设置雾量：\(pct)%")
            return
        }
        if useGateway, let gw = activeGatewayClient {
            Task {
                do {
                    let activeSet = Set(gatewayState?.titan?.activeUns ?? [])
                    for windUn in [138, 139] where activeSet.contains(windUn) {
                        try? await gw.post("/titan/playback", ["un": windUn, "on": false])
                    }
                    try await gw.post("/fog/level", ["level": pct])
                } catch {
                    showToast(error.localizedDescription, isError: true)
                }
            }
            return
        }
        let pctToIdx: [Int: Int] = [5: 90, 10: 91, 15: 92, 20: 93, 50: 94, 100: 95]
        if let idx = pctToIdx[pct] {
            selectExclusiveLighting(page: 0, idx: idx, groupIndices: 90...98)
        }
    }

    /// 配置雾机安全自动停烟倒计时（秒）
    func setFogAutoOff(seconds: Int) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        guard useGateway, let gw = activeGatewayClient else {
            showToast("定时自动停烟需连接统一网关", isError: true)
            return
        }
        Task {
            do {
                try await gw.post("/fog/config", ["autoOffSeconds": seconds])
                showToast("已设置雾机安全保护：\(max(1, seconds / 60)) 分钟自动停烟")
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    func setArenaFader(type: String, value: Double) {
        if connectionStatus == .demo {
            if type == "master" { state?.devices?.arena?.master = value }
            return
        }
        Task {
            do {
                try await client.sendAction("arenaFader", payload: ["type": type, "value": value])
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - Transport (Timecode / Audio)

    func sendTransport(cmd: String, data: [String: Any] = [:]) {
        if connectionStatus == .demo {
            switch cmd {
            case "play": state?.transport?.playing = true
            case "pause": state?.transport?.playing = false
            case "stop":
                state?.transport?.playing = false
                state?.transport?.position = 0
            case "seek":
                if let pos = (data["pos"] ?? data["position"]) as? Double {
                    state?.transport?.position = pos
                }
            default: break
            }
            return
        }
        if cmd == "stop" {
            // 本地先复位进度，界面立即反馈；真实状态由后端 transport 广播校准
            state?.transport?.playing = false
            state?.transport?.position = 0
            Task { await stopShowPlayback() }
            return
        }
        var payloadData = data
        if cmd == "seek" {
            // 桌面端音频引擎读取的是 data.pos；同时保留 position 兼容新版后端
            let pos = (data["pos"] ?? data["position"]) as? Double ?? 0
            payloadData["pos"] = pos
            payloadData["position"] = pos
            state?.transport?.position = pos
        }
        Task {
            do {
                try await client.sendAction("transport", payload: ["cmd": cmd, "data": payloadData])
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - Device Connect / Refresh

    func deviceAction(_ action: String, which: String) {
        if connectionStatus == .demo {
            showToast("演示模式：已模拟 \(which) \(action)")
            return
        }
        Task {
            do {
                try await client.sendAction(action, payload: ["which": which])
                showToast("操作已发送")
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - AI Assistant (PVE Unified Gateway + LiteLLM)

    func sendAIMessage(_ text: String) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        aiMessages.append(AIChatMessage(role: "user", content: trimmed))
        isAISending = true

        if connectionStatus == .demo {
            Task {
                try? await Task.sleep(nanoseconds: 550_000_000)
                if trimmed.contains("全关") || trimmed.contains("关闭所有") {
                    for m in [ConsoleModule.lighting, .madrix, .arena, .timecode] {
                        self.state?.modules[m.rawValue]?.lit = [:]
                    }
                    self.state?.transport?.playing = false
                    self.aiMessages.append(AIChatMessage(
                        role: "assistant",
                        content: "演示模式：已执行展厅安全一键全关。",
                        traceItems: ["全场一键全关 (hall.all_off)"],
                        modelTag: "DEMO"
                    ))
                } else if trimmed.contains("迎宾") {
                    self.aiMessages.append(AIChatMessage(
                        role: "assistant",
                        content: "演示模式：已切换至迎宾全亮模式。",
                        traceItems: ["迎宾全亮 (hall.all_on)"],
                        modelTag: "DEMO"
                    ))
                } else if trimmed.contains("窗帘") {
                    self.aiMessages.append(AIChatMessage(
                        role: "assistant",
                        content: "演示模式：已下发智能窗帘闭环控制指令。",
                        traceItems: ["智能窗帘闭环控制"],
                        modelTag: "DEMO"
                    ))
                } else {
                    self.aiMessages.append(AIChatMessage(
                        role: "assistant",
                        content: "演示模式：已模拟执行「\(trimmed)」。连接 PVE 统一网关后将通过 LiteLLM 调用真实展厅接口。",
                        traceItems: ["模拟执行：\(trimmed)"],
                        modelTag: "DEMO"
                    ))
                }
                self.isAISending = false
            }
            return
        }

        let history: [[String: String]] = aiMessages.suffix(6).map {
            ["role": $0.role, "content": $0.content]
        }
        let modelToUse = selectedAIModel

        Task {
            defer { self.isAISending = false }

            // 1. Primary path: PVE Unified Gateway (/ai/chat -> CT 142 LiteLLM -> Existing Showroom Interfaces)
            if let gw = activeGatewayClient {
                do {
                    let resp = try await gw.sendAIChat(messages: history, model: modelToUse)
                    if resp.superseded == true { return }
                    let items: [String] = (resp.trace ?? []).compactMap { entry in
                        if let s = entry.summary, !s.isEmpty {
                            return entry.ok == false ? "✗ \(s)" : "✓ \(s)"
                        }
                        if let t = entry.tool, !t.isEmpty {
                            return "✓ \(t)"
                        }
                        return nil
                    }
                    let summary: String? = items.isEmpty ? nil : items.joined(separator: " · ")
                    aiMessages.append(AIChatMessage(
                        role: "assistant",
                        content: resp.reply ?? "已完成。",
                        traceSummary: summary,
                        traceItems: items.isEmpty ? nil : items,
                        modelTag: resp.model ?? modelToUse,
                        latencyMs: resp.latencyMs,
                        pendingActions: resp.pending
                    ))
                    self.syncColorsFromGateway(force: true)
                    return
                } catch {
                    // Only fall back to legacy :8338 aiChat if it is explicitly configured & connected
                    let canLegacyFallback = (connectionStatus == .connected && state?.settings?.ai?.configured == true)
                    if !canLegacyFallback {
                        aiMessages.append(AIChatMessage(
                            role: "assistant",
                            content: "AI 总控执行失败：\(error.localizedDescription)"
                        ))
                        return
                    }
                }
            }

            // 2. Legacy :8338 fallback (only when gateway is unavailable and :8338 has its own AI key)
            do {
                let resp = try await client.sendAIChat(messages: history)
                if resp.superseded == true { return }
                let traceStr: String?
                if let trace = resp.trace, !trace.isEmpty {
                    let counts = Dictionary(grouping: trace.compactMap(\.tool), by: { $0 })
                        .map { "\($0.key)×\($0.value.count)" }
                        .sorted()
                        .joined(separator: "、")
                    traceStr = counts.isEmpty ? nil : "已执行：\(counts)"
                } else {
                    traceStr = nil
                }
                aiMessages.append(AIChatMessage(
                    role: "assistant",
                    content: resp.reply ?? "已完成。",
                    traceSummary: traceStr,
                    pendingActions: resp.pending
                ))
            } catch {
                aiMessages.append(AIChatMessage(role: "assistant", content: "执行失败：\(error.localizedDescription)"))
            }
        }
    }

    func confirmAIAction(id: String, approve: Bool) {
        if connectionStatus == .demo {
            showToast(approve ? "已确认执行" : "已取消")
            return
        }
        Task {
            do {
                try await client.sendAction("aiConfirm", payload: ["id": id, "approve": approve])
                showToast(approve ? "已确认并执行" : "已取消该动作")
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    func stopSequence() {
        if connectionStatus == .demo {
            state?.seq = nil
            showToast("已停止时序")
            return
        }
        Task {
            do {
                try await client.sendAction("aiSeqStop")
                showToast("已停止正在运行的时序")
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - Demo Simulation Helpers

    private func handleDemoPress(module: ConsoleModule, page: Int, idx: Int) {
        guard var mod = state?.modules[module.rawValue] else { return }
        var lit = mod.lit ?? [:]
        let key = "\(page):\(idx)"
        let current = lit[key] == true

        switch module {
        case .lighting, .rs485:
            lit[key] = !current
        case .madrix, .arena:
            lit = [:]
            if !current { lit[key] = true }
        case .timecode:
            lit = [key: true]
            if page < mod.pages.count, idx < mod.pages[page].buttons.count {
                let btn = mod.pages[page].buttons[idx]
                state?.transport?.tcKey = key
                state?.transport?.file = btn.audio?.file
                state?.transport?.playing = true
                state?.transport?.position = 0
                showToast("开始播放：\(btn.displayName)")
            }
        }
        mod.lit = lit
        state?.modules[module.rawValue] = mod
    }

    // MARK: - Home Assistant Smart Curtains Control

    enum CurtainPreset {
        case allOpen        // 全通透：日帘>=92% 且 夜帘>=92%
        case softDaylight   // 柔光迎宾：透光日帘铺满（日帘<=8% 且 夜帘<=8%）
        case fullBlackout   // 全遮光演艺：遮光夜帘铺满（日帘>=92% 且 夜帘<=8%）
    }

    enum CurtainAction {
        case open
        case close
        case stop

        var label: String {
            switch self {
            case .open: return "升起"
            case .close: return "降下"
            case .stop: return "停止"
            }
        }
    }

    func applyCurtainPreset(_ preset: CurtainPreset) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.impactOccurred()

        let goal: CurtainGoal
        switch preset {
        case .allOpen: goal = .allOpen
        case .softDaylight: goal = .softDaylight
        case .fullBlackout: goal = .fullBlackout
        }

        ha.startClosedLoop(goal: goal) { [weak self] msg, isErr in
            self?.showToast(msg, isError: isErr)
        }
    }

    func stopAllCurtains() {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UINotificationFeedbackGenerator()
        impact.notificationOccurred(.warning)

        Task {
            let ok = await ha.emergencyStopCurtains()
            showToast(ok ? "已中止复检并急停全部窗帘" : "窗帘急停发送失败", isError: !ok)
        }
    }

    func controlCurtainGroup(side: HABlindSide?, layer: HABlindLayer?, action: CurtainAction) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.impactOccurred()

        let sideLabel = side?.shortTitle ?? "全部"
        let layerLabel = layer?.rawValue ?? "窗帘"

        if action == .stop {
            Task {
                let ok = await ha.emergencyStopCurtains(side: side, layer: layer)
                showToast(ok ? "已发送：\(sideLabel)\(layerLabel)急停" : "指令发送失败", isError: !ok)
            }
            return
        }

        if let layer {
            ha.startClosedLoop(goal: .wingLayer(side: side, layer: layer, open: action == .open)) { [weak self] msg, isErr in
                self?.showToast(msg, isError: isErr)
            }
            return
        }

        let ids = ha.entityIds(side: side, layer: nil)
        guard !ids.isEmpty else {
            showToast("该分组暂无窗帘实体", isError: true)
            return
        }
        Task {
            let ok: Bool
            switch action {
            case .open: ok = await ha.openCover(entityIds: ids)
            case .close: ok = await ha.closeCover(entityIds: ids)
            case .stop: ok = await ha.stopCover(entityIds: ids)
            }
            showToast(ok ? "已发送：\(sideLabel)\(layerLabel)\(action.label)" : "指令发送失败", isError: !ok)
        }
    }

    func controlSingleBlind(entityId: String, action: CurtainAction, label: String) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .light)
        impact.impactOccurred()

        Task {
            let service: String
            switch action {
            case .open: service = "open_cover"
            case .close: service = "close_cover"
            case .stop: service = "stop_cover"
            }
            let ok = await ha.controlSingleMotorSafe(entityId: entityId, service: service)
            if !ok {
                showToast("\(label) \(action.label)失败", isError: true)
            }
        }
    }

    func setSingleBlindPosition(entityId: String, position: Int, label: String) {
        if isScreenLocked {
            showToast("防误触已锁定，请长按解锁", isError: false)
            return
        }
        let impact = UIImpactFeedbackGenerator(style: .light)
        impact.impactOccurred()

        Task {
            let ok = await ha.controlSingleMotorSafe(entityId: entityId, service: "set_cover_position", position: position)
            if !ok {
                showToast("\(label) 位置设置失败", isError: true)
            }
        }
    }
}
