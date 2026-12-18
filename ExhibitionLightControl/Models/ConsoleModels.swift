import Foundation
import SwiftUI

// The venue can override these defaults without committing its network settings.
enum ConsoleDefaults {
    private static func value(_ key: String) -> String? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: key) as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static let host = value("UMXConsoleHost") ?? "127.0.0.1"
    static let gatewayURL = value("UMXGatewayHost").map { "http://\($0):8090" } ?? ""
    static let fallbackSubnet = value("UMXFallbackSubnet")
}

// MARK: - Module Definition

enum ConsoleModule: String, CaseIterable, Identifiable, Codable {
    case lighting
    case madrix
    case arena
    case timecode
    case rs485

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lighting: return "灯光控台"
        case .madrix: return "Madrix 矩阵"
        case .arena: return "Arena 影像"
        case .timecode: return "时间码音频"
        case .rs485: return "RS485 中控"
        }
    }

    var shortTitle: String {
        switch self {
        case .lighting: return "灯光"
        case .madrix: return "Madrix"
        case .arena: return "Arena"
        case .timecode: return "时间码"
        case .rs485: return "RS485"
        }
    }

    var icon: String {
        switch self {
        case .lighting: return "lightbulb.max.fill"
        case .madrix: return "square.grid.3x3.topleft.filled"
        case .arena: return "film.stack.fill"
        case .timecode: return "waveform.badge.magnifyingglass"
        case .rs485: return "cable.connector"
        }
    }

    var codeTag: String {
        switch self {
        case .lighting: return "MOD-01"
        case .madrix: return "MOD-02"
        case .arena: return "MOD-03"
        case .timecode: return "MOD-04"
        case .rs485: return "MOD-05"
        }
    }

    var accentColor: Color {
        switch self {
        case .lighting: return ConsoleTheme.neonGreen
        case .madrix: return ConsoleTheme.neonGreen
        case .arena: return ConsoleTheme.neonPurple
        case .timecode: return ConsoleTheme.neonGreen
        case .rs485: return ConsoleTheme.silver
        }
    }

    var supportsAllOff: Bool {
        self == .lighting || self == .madrix || self == .arena || self == .rs485
    }
}

enum HardwareDevice: String, CaseIterable, Identifiable {
    case overview   // 展厅总控（开场秀 + 全局总控）
    case laser      // 激光系统
    case membrane   // 灯膜天幕（灯膜回路 + 像素光效缩略图）
    case spotlight  // 射灯照明
    case screen     // 大屏影像（大屏画面缩略图 + 总输出）
    case fog        // 烟雾氛围
    case relay      // 机电中控（智能窗帘 + RS485）

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "展厅总控"
        case .laser: return "激光系统"
        case .membrane: return "灯膜天幕"
        case .spotlight: return "筒灯射灯"
        case .screen: return "大屏影像"
        case .fog: return "烟雾氛围"
        case .relay: return "智能窗帘"
        }
    }

    var codeTag: String {
        switch self {
        case .overview: return "HALL-00"
        case .laser: return "DEV-01"
        case .membrane: return "DEV-02"
        case .spotlight: return "DEV-03"
        case .screen: return "DEV-04"
        case .fog: return "DEV-05"
        case .relay: return "DEV-06"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "sparkles.rectangle.stack.fill"
        case .laser: return "rays"
        case .membrane: return "square.grid.3x3.topleft.filled"
        case .spotlight: return "light.beacon.max.fill"
        case .screen: return "display"
        case .fog: return "cloud.fog.fill"
        case .relay: return "blinds.horizontal.closed"
        }
    }

    var isPurpleAccent: Bool {
        self == .screen
    }
}

enum SidebarDestination: Hashable, Identifiable {
    case device(HardwareDevice)
    case ai
    case engineering

    var id: String {
        switch self {
        case .device(let d): return "dev_\(d.rawValue)"
        case .ai: return "ai"
        case .engineering: return "engineering"
        }
    }

    var title: String {
        switch self {
        case .device(let d): return d.title
        case .ai: return "AI 语音控制"
        case .engineering: return "工程调试与连接"
        }
    }
}

// MARK: - Flexible String/Int Helper

struct FlexibleString: Codable, Hashable {
    let value: String

    init(_ value: String = "") { self.value = value }

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) {
            value = s
        } else if let i = try? c.decode(Int.self) {
            value = String(i)
        } else if let d = try? c.decode(Double.self) {
            value = String(d)
        } else if let b = try? c.decode(Bool.self) {
            value = b ? "true" : "false"
        } else {
            value = ""
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(value)
    }
}

// MARK: - Public State Models (matches src/backend.js publicState())

struct ConsoleState: Codable {
    var ui: UIState?
    var modules: [String: ModuleState]
    var settings: PublicSettings?
    var devices: DevicesState?
    var transport: TransportState?
    var seq: SequenceState?
    var scenes: SceneBrief?

    func moduleState(for module: ConsoleModule) -> ModuleState? {
        modules[module.rawValue]
    }
}

struct UIState: Codable {
    var activeModule: String?
    var editMode: Bool?
}

struct ModuleState: Codable {
    var rows: Int
    var cols: Int
    var pages: [PageState]
    var currentPage: Int
    var lit: [String: Bool]?

    func isLit(page: Int, idx: Int) -> Bool {
        lit?["\(page):\(idx)"] == true
    }

    var litCount: Int {
        (lit ?? [:]).values.filter { $0 }.count
    }
}

struct PageState: Codable, Identifiable {
    var name: String
    var buttons: [ButtonItem]

    var id: String { name }
}

struct ButtonItem: Codable, Identifiable, Hashable {
    var id: Int
    var name: String
    var color: String
    var midi: MidiButtonConfig?
    var madrix: MadrixButtonConfig?
    var arena: ArenaButtonConfig?
    var audio: AudioAttachment?
    var offset: Double?
    var code: String?
    var rcode: String?
    var send: Bool?
    var recv: Bool?
    var comment: String?

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "#\(id + 1)" : trimmed
    }

    var isNamed: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasCustomColor: Bool {
        let lower = color.lowercased()
        return !lower.isEmpty && lower != "#000000" && lower != "#000"
    }
}

struct MidiButtonConfig: Codable, Hashable {
    var type: String?
    var channel: Int?
    var value: Int?
    var velocity: Int?
    var gate: String?
    var enabled: Bool?
}

struct MadrixButtonConfig: Codable, Hashable {
    var storage: Int?
    var place: Int?
}

struct ArenaButtonConfig: Codable, Hashable {
    var layer: Int?
    var clip: Int?
}

struct AudioAttachment: Codable, Hashable {
    var file: String
    var name: String
}

// MARK: - Devices & Transport

struct DevicesState: Codable {
    var madrix: MadrixDeviceState?
    var arena: ArenaDeviceState?
    var midi: MidiDeviceState?
    var serial: SerialDeviceState?
    var net: NetDeviceState?
}

struct MadrixPlaceThumb: Codable {
    var key: String?
    var thumb: String?
    var empty: Bool?
    var name: String?
}

struct MadrixDeviceState: Codable {
    var connected: Bool?
    var version: FlexibleString?
    var storage: FlexibleString?
    var place: FlexibleString?
    var effectName: String?
    var lastError: String?
    var master: Double?
    var speed: Double?
    var blackout: Bool?
    var places: [String: MadrixPlaceThumb]?
}

struct ArenaDeviceState: Codable {
    var connected: Bool?
    var lastError: String?
    var master: Double?
    var thumbs: [String: String]?
}

/// 对应后端 runtime.midi：{ desktopConnected, bridge, transport, lastError, mtcError, ... }
struct MidiDeviceState: Codable {
    var desktopConnected: Bool?
    var bridge: Bool?
    var transport: String?
    var lastError: String?
    var mtcError: String?
}

/// 对应后端 runtime.serial：{ listening, bridge, ports, lastError }。
/// 新版后端额外补充 open / port；旧版后端只有 listening，这里两者都兼容。
struct SerialDeviceState: Codable {
    var desktopConnected: Bool?
    var listening: Bool?
    var bridge: Bool?
    var open: Bool?
    var port: String?
    var lastError: String?
    var lastRxPort: String?

    /// 串口是否已打开并在监听
    var isOpen: Bool { open ?? listening ?? false }

    /// 当前串口名（新版后端给 port；旧版只能从最近一次接收的端口推断）
    var portName: String? {
        if let p = port, !p.isEmpty { return p }
        if let p = lastRxPort, !p.isEmpty { return p }
        return nil
    }
}

struct NetDeviceState: Codable {
    var online: Bool?
}

struct TransportState: Codable {
    var playing: Bool?
    var position: Double?
    var duration: Double?
    var file: String?
    var tcKey: String?
    var tcOffset: Double?
    var mtcOut: String?
    var mtcIn: String?
    var mtcRunning: Bool?
    var mtcError: String?
}

// MARK: - Sequence & Scenes

struct SequenceState: Codable {
    /// 后端生成的是字符串（如 "sm3x9k2a"），用 FlexibleString 兼容字符串/数字
    var runId: FlexibleString?
    var module: String?
    var page: Int?
    var status: String? // running / done / error / stopped
    var step: Int?
    var total: Int?
    var fired: Int?
    var actions: Int?
    var gapMs: Int?
    var closePrevious: Bool?
    var loop: Bool?
    var scene: String?
    var rounds: Int?
    var desc: String?
    var error: String?

    var isRunning: Bool {
        status == "running"
    }

    var progress: Double {
        guard let t = total, t > 0 else { return 0 }
        return min(1.0, max(0.0, Double(step ?? 0) / Double(t)))
    }
}

struct SceneBrief: Codable {
    var count: Int?
    var list: [String]?
    var names: [String]?
    var errors: [SceneParseError]?
    var current: String?
    var note: String?

    var sceneNames: [String] {
        if let list, !list.isEmpty {
            return list.map { item in
                if let idx = item.firstIndex(of: "(") {
                    return String(item[..<idx])
                }
                return item
            }
        }
        return names ?? []
    }
}

/// 场景表解析错误：后端返回 { line, msg }，也兼容纯字符串
struct SceneParseError: Codable, Hashable {
    var line: Int?
    var msg: String?

    init(line: Int? = nil, msg: String? = nil) {
        self.line = line
        self.msg = msg
    }

    init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let s = try? single.decode(String.self) {
            line = nil
            msg = s
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        line = try? c.decode(Int.self, forKey: .line)
        msg = (try? c.decode(FlexibleString.self, forKey: .msg))?.value
    }

    var text: String {
        if let line { return "第 \(line) 行：\(msg ?? "")" }
        return msg ?? ""
    }
}

// MARK: - Settings

struct PublicSettings: Codable {
    var web: WebSettings?
    var madrix: MadrixSettings?
    var arena: ArenaSettings?
    var ai: AISettings?
    var serverPort: Int?
    var hasDesktop: Bool?
}

struct WebSettings: Codable {
    var enabled: Bool?
    var host: String?
    var port: Int?
    var account: String?
    var hasPassword: Bool?
    var sessionMinutes: Int?
}

struct MadrixSettings: Codable {
    var enabled: Bool?
    var host: String?
    var port: Int?
    var deck: String?
}

struct ArenaSettings: Codable {
    var enabled: Bool?
    var host: String?
    var port: Int?
}

struct AISettings: Codable {
    var enabled: Bool?
    var configured: Bool?
    var model: String?
    var baseUrl: String?
    var allowPress: Bool?
}

// MARK: - AI Chat Models

struct AIChatMessage: Identifiable, Codable, Equatable {
    let id: UUID
    let role: String // "user" or "assistant"
    var content: String
    var traceSummary: String?
    var traceItems: [String]?
    var modelTag: String?
    var latencyMs: Int?
    var pendingActions: [AIPendingAction]?
    let timestamp: Date

    init(
        id: UUID = UUID(),
        role: String,
        content: String,
        traceSummary: String? = nil,
        traceItems: [String]? = nil,
        modelTag: String? = nil,
        latencyMs: Int? = nil,
        pendingActions: [AIPendingAction]? = nil,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.traceSummary = traceSummary
        self.traceItems = traceItems
        self.modelTag = modelTag
        self.latencyMs = latencyMs
        self.pendingActions = pendingActions
        self.timestamp = timestamp
    }
}

struct AIPendingAction: Identifiable, Codable, Equatable {
    var id: String
    var tool: String?
    var summary: String?
    var desc: String?

    var displayText: String {
        summary ?? desc ?? tool ?? "待确认动作"
    }
}

struct AIChatResponse: Codable {
    var ok: Bool?
    var model: String?
    var latencyMs: Int?
    var reply: String?
    var superseded: Bool?
    var truncated: Bool?
    var pending: [AIPendingAction]?
    var trace: [AITraceEntry]?
}

struct AITraceEntry: Codable, Equatable {
    var tool: String?
    var summary: String?
    var ok: Bool?
}

// MARK: - Server Connection Profile

struct ServerProfile: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var host: String
    var port: Int
    var useHTTPS: Bool

    var baseURLString: String {
        let scheme = useHTTPS ? "https" : "http"
        return "\(scheme)://\(host):\(port)"
    }

    var wsURLString: String {
        let scheme = useHTTPS ? "wss" : "ws"
        return "\(scheme)://\(host):\(port)/ws"
    }
}

// MARK: - Demo State (for offline UI preview before connecting to Windows server)

extension ConsoleState {
    static func demo() -> ConsoleState {
        let lightingNames: [(Int, String, String)] = [
            (0, "展厅全亮 · 迎宾模式", "#B45309"),
            (1, "序厅主题光效", "#0369A1"),
            (2, "核心展区聚光", "#1D4ED8"),
            (3, "沉浸式漫游 · 蓝紫", "#6D28D9"),
            (4, "产品展示 · 纯白高显", "#0F766E"),
            (5, "沙盘联动照明", "#15803D"),
            (6, "VIP 接待暖光", "#C2410C"),
            (7, "演讲模式 · 压暗观众区", "#334155"),
            (8, "动感追光序列", "#A21CAF"),
            (9, "闭馆节能巡检", "#1E293B"),
            (10, "过道引导灯带", "#0369A1"),
            (11, "顶棚星空呼吸", "#6D28D9"),
        ]

        var lightingButtons: [ButtonItem] = (0..<100).map { i in
            let match = lightingNames.first(where: { $0.0 == i })
            return ButtonItem(
                id: i,
                name: match?.1 ?? "",
                color: match?.2 ?? "#000000",
                midi: MidiButtonConfig(type: "cc", channel: 0, value: i + 1, velocity: 127, gate: "toggle", enabled: true),
                madrix: MadrixButtonConfig(storage: 1, place: i + 1),
                arena: ArenaButtonConfig(layer: 1, clip: i + 1),
                audio: nil,
                offset: 0,
                comment: match != nil ? "展厅常用预设" : ""
            )
        }
        // Ensure id stays clean
        lightingButtons = lightingButtons.map { $0 }

        let madrixNames: [(Int, String, String)] = [
            (0, "流动极光矩阵", "#0369A1"),
            (1, "金色星河涌动", "#B45309"),
            (2, "科技蓝脉冲波", "#1D4ED8"),
            (3, "呼吸暖白氛围", "#0F766E"),
            (4, "全彩迎宾渐变", "#A21CAF"),
            (5, "品牌LOGO像素墙", "#6D28D9"),
        ]
        let madrixButtons: [ButtonItem] = (0..<100).map { i in
            let match = madrixNames.first(where: { $0.0 == i })
            return ButtonItem(
                id: i,
                name: match?.1 ?? "",
                color: match?.2 ?? "#000000",
                madrix: MadrixButtonConfig(storage: 1, place: i + 1)
            )
        }

        let arenaNames: [(Int, String, String)] = [
            (0, "主屏 · 企业宣传片", "#6D28D9"),
            (1, "主屏 · 粒子数据背景", "#0369A1"),
            (2, "环幕 · 未来城市", "#1D4ED8"),
            (3, "欢迎领导莅临 KV", "#B45309"),
            (4, "黑场待机画面", "#1E293B"),
        ]
        let arenaButtons: [ButtonItem] = (0..<100).map { i in
            let match = arenaNames.first(where: { $0.0 == i })
            return ButtonItem(
                id: i,
                name: match?.1 ?? "",
                color: match?.2 ?? "#000000",
                arena: ArenaButtonConfig(layer: 1, clip: i + 1)
            )
        }

        let tcNames: [(Int, String, String, String)] = [
            (0, "开场光影秀 · 完整版", "#15803D", "opening_show.mp3"),
            (1, "企业发展历程配乐", "#0369A1", "history_bgm.mp3"),
            (2, "沉浸式尾厅大秀", "#6D28D9", "finale_show.wav"),
            (3, "日常迎宾轻音乐", "#B45309", "welcome_ambient.mp3"),
        ]
        let tcButtons: [ButtonItem] = (0..<25).map { i in
            let match = tcNames.first(where: { $0.0 == i })
            return ButtonItem(
                id: i,
                name: match?.1 ?? "",
                color: match?.2 ?? "#000000",
                audio: match != nil ? AudioAttachment(file: "/audio/\(match!.3)", name: match!.3) : nil,
                offset: 0
            )
        }

        let rsNames: [(Int, String, String, String)] = [
            (0, "展厅大门 · 开门", "#15803D", "01 05 00 00 FF 00"),
            (1, "展厅大门 · 关门", "#B91C1C", "01 05 00 00 00 00"),
            (2, "投影幕布 · 下降", "#0369A1", "02 06 00 01 00 01"),
            (3, "投影幕布 · 升起", "#B45309", "02 06 00 01 00 02"),
            (4, "强电总闸 · 开启", "#0F766E", "03 05 00 00 FF 00"),
            (5, "强电总闸 · 切断", "#B91C1C", "03 05 00 00 00 00"),
        ]
        let rsButtons: [ButtonItem] = (0..<25).map { i in
            let match = rsNames.first(where: { $0.0 == i })
            return ButtonItem(
                id: i,
                name: match?.1 ?? "",
                color: match?.2 ?? "#000000",
                code: match?.3 ?? "",
                rcode: "",
                send: true,
                recv: true
            )
        }

        return ConsoleState(
            ui: UIState(activeModule: "lighting", editMode: false),
            modules: [
                "lighting": ModuleState(rows: 10, cols: 10, pages: [
                    PageState(name: "主展区预设", buttons: lightingButtons),
                    PageState(name: "序厅与过道", buttons: (100..<200).map { ButtonItem(id: $0, name: "", color: "#000000") })
                ], currentPage: 0, lit: ["0:0": true, "0:4": true]),
                "madrix": ModuleState(rows: 10, cols: 10, pages: [
                    PageState(name: "像素矩阵 1", buttons: madrixButtons)
                ], currentPage: 0, lit: ["0:0": true]),
                "arena": ModuleState(rows: 10, cols: 10, pages: [
                    PageState(name: "大屏视效 1", buttons: arenaButtons)
                ], currentPage: 0, lit: ["0:1": true]),
                "timecode": ModuleState(rows: 5, cols: 5, pages: [
                    PageState(name: "光影秀曲目", buttons: tcButtons)
                ], currentPage: 0, lit: ["0:0": true]),
                "rs485": ModuleState(rows: 5, cols: 5, pages: [
                    PageState(name: "展厅机电", buttons: rsButtons)
                ], currentPage: 0, lit: ["0:4": true]),
            ],
            settings: PublicSettings(
                web: WebSettings(enabled: true, host: "0.0.0.0", port: 8338, account: "admin", hasPassword: false, sessionMinutes: 480),
                madrix: MadrixSettings(enabled: true, host: "192.0.2.50", port: 80, deck: "A"),
                arena: ArenaSettings(enabled: true, host: "192.0.2.51", port: 8080),
                ai: AISettings(enabled: true, configured: true, model: "deepseek-chat", baseUrl: "https://api.deepseek.com/v1", allowPress: true),
                serverPort: 8338,
                hasDesktop: true
            ),
            devices: DevicesState(
                madrix: MadrixDeviceState(connected: true, version: FlexibleString("5.5"), storage: FlexibleString("1"), place: FlexibleString("1"), effectName: "流动极光矩阵", master: 220, speed: 1.0, blackout: false),
                arena: ArenaDeviceState(connected: true, master: 255),
                midi: MidiDeviceState(desktopConnected: true, transport: "winrt"),
                serial: SerialDeviceState(desktopConnected: true, open: true, port: "COM3"),
                net: NetDeviceState(online: true)
            ),
            transport: TransportState(
                playing: false,
                position: 42.5,
                duration: 185.0,
                file: "/audio/opening_show.mp3",
                tcKey: "0:0",
                tcOffset: 0,
                mtcOut: "00:00:42:12",
                mtcIn: "",
                mtcRunning: false
            ),
            seq: nil,
            scenes: SceneBrief(
                count: 4,
                list: [
                    "迎宾模式(lightingP1×4格 循环)",
                    "VIP深度讲解(lightingP1×3格 + arenaP1×2格 单次)",
                    "动感科技秀(lightingP1×6格 + madrixP1×3格 循环)",
                    "节能闭馆(lightingP1×2格 单次)"
                ],
                current: ""
            )
        )
    }
}
