import SwiftUI
import UIKit

// MARK: - Lightweight Base64 Thumbnail Cache

final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 240
    }

    func image(forKey key: String, dataURI: String?) -> UIImage? {
        guard let dataURI, !dataURI.isEmpty else { return nil }
        let cacheKey = "\(key)_\(dataURI.count)" as NSString
        if let cached = cache.object(forKey: cacheKey) {
            return cached
        }
        let b64: String
        if let range = dataURI.range(of: "base64,") {
            b64 = String(dataURI[range.upperBound...])
        } else {
            b64 = dataURI
        }
        guard let data = Data(base64Encoded: b64), let img = UIImage(data: data) else {
            return nil
        }
        cache.setObject(img, forKey: cacheKey)
        return img
    }
}

// MARK: - Resolved Button Reference (Clean Hardware Abstraction)

struct ResolvedControl: Identifiable {
    let module: ConsoleModule
    let page: Int
    let idx: Int
    let title: String
    let subtitle: String?
    let isLit: Bool
    let isDanger: Bool

    var id: String { "\(module.rawValue)_\(page)_\(idx)" }
}

// MARK: - Verified Showroom Hardware Catalogs

private enum ShowroomCatalog {
    static let titan14Colors: [(offset: Int, name: String, hex: String, rgb: [Int])] = [
        (0, "白", "#FFFFFF", [255, 255, 255]),
        (1, "红", "#FF1E28", [255, 0, 0]),
        (2, "绿", "#00E650", [0, 255, 0]),
        (3, "蓝", "#1D4ED8", [0, 0, 255]),
        (4, "品红", "#E024D0", [255, 0, 255]),
        (5, "青", "#00E5FF", [0, 255, 255]),
        (6, "黄", "#FACC15", [255, 255, 0]),
        (7, "玫红", "#EC4899", [255, 0, 127]),
        (8, "紫", "#7201FF", [127, 0, 255]),
        (9, "橙", "#FF8000", [255, 127, 0]),
        (10, "黄绿", "#DAFC08", [127, 255, 0]),
        (11, "天蓝", "#0EA5E9", [0, 127, 255]),
        (12, "春绿", "#10B981", [0, 255, 127]),
        (13, "消光", "#111111", [0, 0, 0]),
    ]

    static let madrixVerifiedSlots: [Int] = Array(1...33) + [47, 49]

    static let arenaL1Clips: [(clip: Int, name: String)] = [
        (1, "纯色 1"), (2, "纯色 2"), (3, "纯色 3"), (4, "纯色 4"),
        (5, "LOGO_1"), (6, "LOGO_2"), (7, "LOGO"), (8, "LOGO_3"),
        (9, "LOGO_5"), (10, "LOGO_9A"), (11, "LOGO_9B"), (12, "径向旋转"),
        (13, "Zpulse2"), (14, "Zspace8s"), (15, "Z 空间旋"), (16, "Z 空间双旋"),
        (17, "全景旋 X2"), (18, "全景旋 X3"), (19, "宽方格 X1"), (20, "宽方格 X2"),
        (21, "宽方格 X3"), (22, "宽方格 X4"), (23, "宽方格 X5"), (24, "全景线 04"),
        (25, "全景线 05"), (26, "全景线 06"), (27, "mir-01"), (28, "mir-02"),
        (29, "mir-03"), (30, "mir-04"), (31, "waves-01"), (32, "waves-02"),
        (33, "waves-03"), (34, "waves-04"), (35, "海浪波纹"), (36, "loop-05"),
        (37, "loop-07"),
    ]

    static let arenaL2Clips: [(clip: Int, name: String, subtitle: String)] = [
        (1, "画板 1", "L2:C1 · 前景叠层"),
        (2, "UMX-1", "L2:C2 · 品牌主标识"),
        (3, "UMX-2", "L2:C3 · 动态标识"),
        (4, "UMX-3", "L2:C4 · 视觉标识"),
    ]

    static let arenaTintSwatches: [(name: String, hex: String, rgb: [Int]?)] = [
        ("原色无染色", "#FFFFFF", nil),
        ("UMX绿", "#DAFC08", [218, 252, 8]),
        ("赛博紫", "#7201FF", [114, 1, 255]),
        ("中国红", "#FF1E28", [255, 0, 0]),
        ("科技青", "#00F0FF", [0, 255, 255]),
        ("深海蓝", "#1D4ED8", [0, 64, 255]),
        ("琥珀金", "#FF8000", [255, 128, 0]),
        ("赛博品红", "#FF00CC", [255, 0, 255]),
        ("明黄", "#FACC15", [255, 255, 0]),
    ]
}

// MARK: - Main Hardware Device Router

struct HardwareDeviceView: View {
    @EnvironmentObject private var store: ConsoleStore
    let device: HardwareDevice

    var body: some View {
        switch device {
        case .overview:
            HallOverviewView()
        case .laser:
            LaserControlView()
        case .membrane:
            MembraneControlView()
        case .spotlight:
            SpotlightControlView()
        case .screen:
            ScreenVisualControlView()
        case .fog:
            FogAtmosphereControlView()
        case .relay:
            CurtainsControlView(ha: store.ha)
        }
    }
}

// MARK: - Shared Helpers to Query Live Hardware State

extension ConsoleStore {
    func lightingControl(page: Int, idx: Int, customTitle: String? = nil, customSubtitle: String? = nil, danger: Bool = false) -> ResolvedControl? {
        guard let mod = state?.moduleState(for: .lighting),
              page < mod.pages.count,
              idx < mod.pages[page].buttons.count else { return nil }
        let btn = mod.pages[page].buttons[idx]
        let rawName = btn.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if rawName.isEmpty || rawName == "空" || rawName == "预留" { return nil }
        return ResolvedControl(
            module: .lighting,
            page: page,
            idx: idx,
            title: customTitle ?? rawName,
            subtitle: customSubtitle,
            isLit: isLightingActive(page: page, idx: idx),
            isDanger: danger
        )
    }

    func isLightingActive(page: Int, idx: Int) -> Bool {
        if useGateway, page == 0,
           let un = Self.lightingIdxToTitanUn[idx],
           let active = gatewayState?.titan?.activeUns {
            return active.contains(un)
        }
        return state?.moduleState(for: .lighting)?.isLit(page: page, idx: idx) == true
    }

    func lightingRange(page: Int, indices: ClosedRange<Int>) -> [ResolvedControl] {
        indices.compactMap { lightingControl(page: page, idx: $0) }
    }

    func activeCount(for device: HardwareDevice) -> Int {
        switch device {
        case .overview:
            let show = isOpeningShowPlaying ? 1 : 0
            let lasers = (0...19).filter { isLightingActive(page: 0, idx: $0) }.count
            let spots = (70...79).filter { isLightingActive(page: 0, idx: $0) }.count
            return show + (lasers > 0 ? 1 : 0) + (spots > 0 ? 1 : 0)
        case .laser:
            return (0...19).filter { isLightingActive(page: 0, idx: $0) }.count
        case .membrane:
            if useGateway {
                return gatewayState?.madrix?.blackout == false ? 1 : 0
            }
            return state?.devices?.madrix?.blackout == false ? 1 : 0
        case .spotlight:
            return (70...79).filter { isLightingActive(page: 0, idx: $0) }.count
                + (isLightingActive(page: 0, idx: 85) ? 1 : 0)
        case .screen:
            if useGateway {
                let l1 = (gatewayState?.arena?.activeL1Clip ?? 0) > 0 ? 1 : 0
                let l2 = (gatewayState?.arena?.activeL2Clip ?? 0) > 0 ? 1 : 0
                return l1 + l2
            }
            return state?.moduleState(for: .arena)?.litCount ?? 0
        case .fog:
            if useGateway, let lvl = gatewayState?.titan?.activeFogLevel, lvl > 0 {
                return 1
            }
            let fogOn = (90...95).contains { isLightingActive(page: 0, idx: $0) }
            let windOn = (97...98).contains { isLightingActive(page: 0, idx: $0) }
            return (fogOn || windOn) ? 1 : 0
        case .relay:
            return ha.loweredCount
        }
    }

    func trigger(_ control: ResolvedControl) {
        pressButton(module: control.module, page: control.page, idx: control.idx)
    }
}

// MARK: - 0. 展厅总控 (Overview: 3D Twin + Opening Show Director + Quick Scenes + Curtains + Global Color)

private struct HallOverviewView: View {
    @EnvironmentObject private var store: ConsoleStore
    @State private var scrubPos: Double = 0
    @State private var isScrubbing = false

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                // 1. Real-Time 3D Exhibition Hall Digital Twin
                if Bundle.main.url(forResource: "HallModel", withExtension: "usdz") != nil {
                    HallLive3DCard()
                }

                // 2. Opening Show Director Card (Auto IR Audio Switch + Filter Reset + MTC Sync)
                openingShowCard

                // 3. One-Tap Verified Showroom Scenes (Replaces broken legacy CH-68/69 tiles)
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeader("QUICK SCENES // 展厅高频快捷场景")

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 185, maximum: 260), spacing: 12)], spacing: 12) {
                        sceneActionTile(
                            code: "SCENE-01",
                            title: "迎宾全亮",
                            subtitle: "纯白灯膜 · 射灯全亮 · 大屏还原",
                            icon: "sun.max.fill",
                            accent: ConsoleTheme.neonGreen
                        ) {
                            store.applyWelcomeBrightScene()
                        }

                        sceneActionTile(
                            code: "SCENE-02",
                            title: "原色纯白复位",
                            subtitle: "三端滤镜一键还原无染色",
                            icon: "arrow.counterclockwise",
                            accent: ConsoleTheme.white
                        ) {
                            store.resetHallAllColors()
                        }

                        sceneActionTile(
                            code: "SCENE-03",
                            title: "大屏清屏",
                            subtitle: "清空大屏所有在播图层",
                            icon: "tv.slash",
                            accent: ConsoleTheme.neonPurple
                        ) {
                            store.clearArenaScreen(layer: nil)
                        }

                        sceneActionTile(
                            code: "SAFETY",
                            title: "一键停烟",
                            subtitle: "立即关闭雾机与低风散雾",
                            icon: "smoke.fill",
                            accent: ConsoleTheme.error
                        ) {
                            store.stopAllFog()
                        }
                    }
                }

                // 4. Smart Curtains Quick Bar (Home Assistant 18 Blinds)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        sectionHeader("SMART CURTAINS // 展厅遮阳快捷控")
                        Spacer()
                        UMXTag(
                            text: store.ha.status.isOnline ? "HA 在线 · \(store.ha.blinds.count) 扇" : store.ha.status.label,
                            variant: store.ha.status.isOnline ? .accent : .outline
                        )
                        Button("单窗详控 →") {
                            store.destination = .device(.relay)
                        }
                        .buttonStyle(UMXButtonStyle(variant: .ghost, compact: true))
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            Button {
                                store.applyCurtainPreset(.allOpen)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "sun.max.fill")
                                    Text("全通透升起")
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(UMXButtonStyle(variant: .accent, compact: true))

                            Button {
                                store.applyCurtainPreset(.softDaylight)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "sun.haze.fill")
                                    Text("柔光迎宾")
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(UMXButtonStyle(variant: .secondary, compact: true))

                            Button {
                                store.applyCurtainPreset(.fullBlackout)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "moon.stars.fill")
                                    Text("全遮光演艺")
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(UMXButtonStyle(variant: .purple, compact: true))

                            Button {
                                store.stopAllCurtains()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "stop.fill")
                                    Text("急停")
                                }
                            }
                            .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
                        }

                        if let orch = store.ha.orchestration {
                            HStack(spacing: 8) {
                                if orch.isRunning {
                                    ProgressView()
                                        .tint(ConsoleTheme.neonGreen)
                                        .scaleEffect(0.75)
                                } else {
                                    Image(systemName: orch.isWarning ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(orch.isWarning ? ConsoleTheme.error : ConsoleTheme.neonGreen)
                                }
                                Text("\(orch.title)：\(orch.detail)")
                                    .font(ConsoleTheme.data(11))
                                    .foregroundStyle(orch.isWarning ? ConsoleTheme.error : ConsoleTheme.textSecondary)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.top, 2)
                        }
                    }
                    .padding(14)
                    .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
                }

                // 5. Full-Hall 3-Way Color Sync (Swatch-First + Collapsible Precision Wheel)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        sectionHeader("GLOBAL COLOR // 全场三端联动调色")
                        Spacer()
                        syncToggleChip("灯膜天幕", isOn: $store.syncHallMembrane)
                        syncToggleChip("射灯+激光", isOn: $store.syncHallFixtures)
                        syncToggleChip("主大屏", isOn: $store.syncHallScreen)
                    }

                    UMXColorPickerView(
                        title: "HALL MASTER COLOR // 全场联动色盘",
                        subtitle: store.lastMatchedFixtureColorName.isEmpty
                            ? "一键直达 10 款展厅主题色 · 可展开精细色轮无极调色"
                            : "灯膜精确 RGBW · 射灯/激光当前命中：\(store.lastMatchedFixtureColorName)",
                        showWhiteChannel: true,
                        defaultExpanded: false,
                        red: $store.madrixRed,
                        green: $store.madrixGreen,
                        blue: $store.madrixBlue,
                        white: $store.madrixWhite,
                        onColorCommit: { r, g, b, w in
                            store.applyHallGlobalColor(r: r, g: g, b: b, w: w, finalCommit: false)
                        },
                        onColorFinalCommit: { r, g, b, w in
                            store.applyHallGlobalColor(r: r, g: g, b: b, w: w, finalCommit: true)
                        }
                    )
                }

                // 6. Hardware Zone Quick Jump
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeader("HARDWARE ZONES // 按展厅分区直达")

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 300), spacing: 12)], spacing: 12) {
                        ForEach(HardwareDevice.allCases.filter { $0 != .overview }) { dev in
                            let active = store.activeCount(for: dev)
                            let accent = dev.isPurpleAccent ? ConsoleTheme.neonPurple : ConsoleTheme.neonGreen
                            Button {
                                store.destination = .device(dev)
                            } label: {
                                HStack(spacing: 14) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                                            .fill(active > 0 ? accent : ConsoleTheme.g200)
                                            .frame(width: 44, height: 44)
                                        Image(systemName: dev.icon)
                                            .font(.system(size: 18, weight: .bold))
                                            .foregroundStyle(active > 0 ? (dev.isPurpleAccent ? ConsoleTheme.white : ConsoleTheme.black) : ConsoleTheme.white)
                                    }

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(dev.title)
                                            .font(.system(size: 16, weight: .bold))
                                            .foregroundStyle(ConsoleTheme.white)
                                        Text(active > 0 ? "ACTIVE · \(active) 项运行中" : "STANDBY · 待机")
                                            .font(ConsoleTheme.data(11, weight: .bold))
                                            .foregroundStyle(active > 0 ? accent : ConsoleTheme.textMuted)
                                    }

                                    Spacer()

                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(ConsoleTheme.textMuted)
                                }
                                .padding(14)
                                .glassCard(
                                    cornerRadius: ConsoleTheme.radiusCard,
                                    fill: ConsoleTheme.g100,
                                    border: active > 0 ? accent.opacity(0.65) : ConsoleTheme.divider
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(20)
        }
        .onAppear {
            store.fetchMadrixColor()
        }
    }

    private var openingShowCard: some View {
        let isPlaying = store.isOpeningShowPlaying
        let duration = store.openingShowDuration
        let position = isScrubbing ? scrubPos : store.openingShowPosition
        let tcBtn = store.state?.moduleState(for: .timecode)?.pages.first?.buttons.first
        let showTitle = (tcBtn?.name.isEmpty == false ? tcBtn!.name : "UMX 开场光影秀")

        return VStack(spacing: 14) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        UMXTag(text: isPlaying ? "SHOW LIVE" : "SHOW READY", variant: isPlaying ? .accent : .outline)
                        Text("01 红外切音源 → 02 滤镜复位 → 03 MTC 声光同步")
                            .font(ConsoleTheme.data(10, weight: .bold))
                            .foregroundStyle(ConsoleTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Text(showTitle)
                        .font(ConsoleTheme.heading(22, weight: .bold))
                        .foregroundStyle(ConsoleTheme.white)
                }

                Spacer()

                Button {
                    store.switchOpeningShowAudioOnly()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "speaker.wave.2.fill")
                        Text("切开场音源")
                    }
                }
                .buttonStyle(UMXButtonStyle(variant: .ghost, compact: true))

                Button(isPlaying ? "重播开场秀" : "一键启动开场秀") {
                    store.startOpeningShow()
                }
                .buttonStyle(UMXButtonStyle(variant: .accent))

                if isPlaying || position > 0.5 {
                    Button(isPlaying ? "暂停" : "继续") {
                        store.sendTransport(cmd: isPlaying ? "pause" : "play")
                    }
                    .buttonStyle(UMXButtonStyle(variant: .secondary))

                    Button("停止归位") {
                        store.stopOpeningShow()
                    }
                    .buttonStyle(UMXButtonStyle(variant: .danger))
                }
            }

            HStack(spacing: 12) {
                Text(formatTime(position))
                    .font(ConsoleTheme.data(12, weight: .bold))
                    .foregroundStyle(isPlaying ? ConsoleTheme.neonGreen : ConsoleTheme.textSecondary)
                    .frame(width: 46, alignment: .leading)

                UMXSlider(
                    value: Binding(
                        get: { min(duration, max(0, position)) },
                        set: { isScrubbing = true; scrubPos = $0 }
                    ),
                    range: 0...duration,
                    step: 0.5,
                    fillColor: ConsoleTheme.neonGreen
                ) {
                    isScrubbing = false
                    store.sendTransport(cmd: "seek", data: ["position": scrubPos])
                }

                Text(formatTime(duration))
                    .font(ConsoleTheme.data(12))
                    .foregroundStyle(ConsoleTheme.textSecondary)
                    .frame(width: 46, alignment: .trailing)
            }
        }
        .padding(18)
        .glassCard(
            cornerRadius: ConsoleTheme.radiusCard,
            fill: ConsoleTheme.g100,
            border: isPlaying ? ConsoleTheme.neonGreen : ConsoleTheme.divider
        )
    }

    private func sceneActionTile(
        code: String,
        title: String,
        subtitle: String,
        icon: String,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(code)
                        .font(ConsoleTheme.data(10, weight: .bold))
                        .foregroundStyle(ConsoleTheme.textMuted)
                    Spacer()
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(accent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(ConsoleTheme.white)
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                        .lineLimit(1)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.g300)
        }
        .buttonStyle(.plain)
    }

    private func syncToggleChip(_ title: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 6) {
                Rectangle()
                    .fill(isOn.wrappedValue ? ConsoleTheme.neonGreen : ConsoleTheme.g500)
                    .frame(width: 6, height: 6)
                Text(title)
                    .font(ConsoleTheme.data(10, weight: .bold))
                    .foregroundStyle(isOn.wrappedValue ? ConsoleTheme.white : ConsoleTheme.textMuted)
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .glassCard(
                cornerRadius: ConsoleTheme.radiusSubtle,
                fill: isOn.wrappedValue ? ConsoleTheme.g200 : ConsoleTheme.black,
                border: isOn.wrappedValue ? ConsoleTheme.neonGreen.opacity(0.7) : ConsoleTheme.divider
            )
        }
        .buttonStyle(.plain)
    }

    private func formatTime(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

// MARK: - 1. 激光系统 (Laser: Real Batch Master + 14-Color Direct Palette + Live Beam Dynamic FX & 20 Formations)

private struct LaserControlView: View {
    @EnvironmentObject private var store: ConsoleStore
    @State private var renameTarget: EffectRenameTarget?
    @State private var renameDraft: String = ""

    private var liveLaserRGB: (r: Double, g: Double, b: Double) {
        (Double(store.laserRed) / 255.0, Double(store.laserGreen) / 255.0, Double(store.laserBlue) / 255.0)
    }

    var body: some View {
        let activeUnitCount = (0...19).filter { store.isLightingActive(page: 0, idx: $0) }.count
        let masterGateOn = store.isLightingActive(page: 0, idx: 28)

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                // 1. Laser Master Control Deck
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            UMXTag(text: "ACTIVE \(activeUnitCount) / 20", variant: activeUnitCount > 0 ? .accent : .outline)
                            UMXTag(text: masterGateOn ? "开光总闸 ON" : "开光总闸 OFF", variant: masterGateOn ? .accent : .outline)
                        }
                        Text("LASER MASTER // 激光总控与造型编组")
                            .font(ConsoleTheme.heading(17, weight: .bold))
                            .foregroundStyle(ConsoleTheme.white)
                    }

                    Spacer()

                    Button {
                        store.pressButton(module: .lighting, page: 0, idx: 28)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: masterGateOn ? "bolt.fill" : "bolt.slash")
                            Text(masterGateOn ? "开光已启" : "激光开光")
                        }
                    }
                    .buttonStyle(UMXButtonStyle(variant: masterGateOn ? .accent : .secondary, compact: true))

                    Button("激光全开") {
                        store.setAllLasers(on: true)
                    }
                    .buttonStyle(UMXButtonStyle(variant: .primary, compact: true))

                    Button("仅关动效") {
                        store.turnOffLaserEffects()
                    }
                    .buttonStyle(UMXButtonStyle(variant: .secondary, compact: true))

                    Button("激光全关") {
                        store.setAllLasers(on: false)
                    }
                    .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
                }
                .padding(18)
                .glassCard(
                    cornerRadius: ConsoleTheme.radiusCard,
                    fill: ConsoleTheme.g100,
                    border: activeUnitCount > 0 ? ConsoleTheme.neonGreen.opacity(0.6) : ConsoleTheme.divider
                )

                // 2. Direct 14-Color Official Laser Hardware Palette
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        sectionHeader("LASER PALETTE // 激光控台 14 色直达（预览光束实时随色变化）")
                        Spacer()
                        if !store.lastMatchedLaserColorName.isEmpty {
                            UMXTag(text: "当前：\(store.lastMatchedLaserColorName)", variant: .accent)
                        }
                    }

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 7), spacing: 10) {
                        ForEach(ShowroomCatalog.titan14Colors, id: \.offset) { item in
                            let selected = store.lastMatchedLaserColorName == item.name
                            HardwarePaletteSwatchCard(
                                name: item.name,
                                hex: item.hex,
                                isSelected: selected,
                                isBlack: item.offset == 13
                            ) {
                                store.selectLaserPalette(offset: item.offset, name: item.name, rgb: item.rgb)
                            }
                        }
                    }
                    .padding(14)
                    .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
                }

                // 3. Live Animated Dynamic Choreography FX & 20 Laser Formations (Single 20fps Timeline)
                TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 10) {
                            sectionHeader("DYNAMIC FX // 8 款激光动态造型与律动（实时光束预览 · 长按可自定义名称）")
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200, maximum: 260), spacing: 12)], spacing: 12) {
                                ForEach(LaserEffectCatalog.dynamicFX) { fx in
                                    let cKey = "laser_fx_\(fx.idx)"
                                    let isLit = store.isLightingActive(page: 0, idx: fx.idx)
                                    UMXVisualEffectCard(
                                        customKey: cKey,
                                        defaultTitle: fx.title,
                                        resolvedTitle: store.effectTitle(for: cKey, fallback: fx.title),
                                        hasCustomTitle: store.hasCustomEffectTitle(for: cKey),
                                        subtitle: fx.subtitle,
                                        slotCode: String(format: "FX-%02d", fx.idx - 19),
                                        motionBadge: fx.badge,
                                        isActive: isLit,
                                        activeAccent: ConsoleTheme.neonGreen,
                                        activeForeground: ConsoleTheme.black,
                                        previewAspect: 1.65,
                                        onTap: {
                                            store.pressButton(module: .lighting, page: 0, idx: fx.idx)
                                        },
                                        onRequestRename: {
                                            renameDraft = store.effectTitle(for: cKey, fallback: fx.title)
                                            renameTarget = EffectRenameTarget(id: cKey, defaultTitle: fx.title)
                                        },
                                        onResetTitle: {
                                            store.setCustomEffectTitle(nil, for: cKey)
                                        }
                                    ) { _ in
                                        LaserLivePreview(mode: .dynamicFX(fx.idx), time: t, laserRGB: liveLaserRGB, isActive: isLit)
                                    }
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            sectionHeader("LASER FORMATIONS // 20 组控台激光造型与编组（长按卡片可自定义名称）")
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 185, maximum: 245), spacing: 12)], spacing: 12) {
                                ForEach(0..<20, id: \.self) { idx in
                                    let cKey = "laser_unit_\(idx)"
                                    let defTitle = String(format: "激光造型 %02d", idx + 1)
                                    let isLit = store.isLightingActive(page: 0, idx: idx)
                                    let un = ConsoleStore.lightingIdxToTitanUn[idx] ?? (67 + idx)
                                    UMXVisualEffectCard(
                                        customKey: cKey,
                                        defaultTitle: defTitle,
                                        resolvedTitle: store.effectTitle(for: cKey, fallback: defTitle),
                                        hasCustomTitle: store.hasCustomEffectTitle(for: cKey),
                                        subtitle: "4 轨激光矩阵预设 · Cue \(un)",
                                        slotCode: String(format: "L-%02d", idx + 1),
                                        motionBadge: isLit ? "输出中" : "造型预设",
                                        isActive: isLit,
                                        activeAccent: ConsoleTheme.neonGreen,
                                        activeForeground: ConsoleTheme.black,
                                        previewAspect: 1.65,
                                        onTap: {
                                            store.pressButton(module: .lighting, page: 0, idx: idx)
                                        },
                                        onRequestRename: {
                                            renameDraft = store.effectTitle(for: cKey, fallback: defTitle)
                                            renameTarget = EffectRenameTarget(id: cKey, defaultTitle: defTitle)
                                        },
                                        onResetTitle: {
                                            store.setCustomEffectTitle(nil, for: cKey)
                                        }
                                    ) { _ in
                                        LaserLivePreview(mode: .formation(idx), time: t, laserRGB: liveLaserRGB, isActive: isLit)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
        .alert("自定义效果名称", isPresented: Binding(get: { renameTarget != nil }, set: { if !$0 { renameTarget = nil } })) {
            TextField("输入更直观的中文名称", text: $renameDraft)
            Button("取消", role: .cancel) { renameTarget = nil }
            Button("保存") {
                if let target = renameTarget {
                    store.setCustomEffectTitle(renameDraft, for: target.id)
                }
                renameTarget = nil
            }
        } message: {
            if let target = renameTarget {
                Text("默认名称：\(target.defaultTitle)（留空保存可恢复默认）")
            }
        }
    }
}

// MARK: - 2. 灯膜天幕 (Membrane: Unified MADRIX Deck + Swatch Color Picker + 35 Live Animated Pixel Effects)

private struct MembraneControlView: View {
    @EnvironmentObject private var store: ConsoleStore
    @State private var selectedCategory: MadrixEffectCategory = .all
    @State private var renameTarget: EffectRenameTarget?
    @State private var renameDraft: String = ""
    @State private var masterVal: Double = 255
    @State private var speedVal: Double = 1.0
    @State private var draggingMaster = false
    @State private var draggingSpeed = false
    @State private var masterCooldownUntil: Date = .distantPast
    @State private var speedCooldownUntil: Date = .distantPast
    @State private var lastMasterSentAt: Date = .distantPast
    @State private var lastSpeedSentAt: Date = .distantPast

    private var madrix: MadrixDeviceState? { store.state?.devices?.madrix }

    private var isBlackout: Bool {
        store.gatewayState?.madrix?.blackout ?? (madrix?.blackout == true)
    }

    private var activePresetKey: String {
        if let gwPreset = store.gatewayState?.madrix?.preset, !gwPreset.isEmpty {
            return gwPreset
        }
        if let s = madrix?.storage?.value, !s.isEmpty, let p = madrix?.place?.value, !p.isEmpty {
            return "S\(s)P\(p)"
        }
        return "S1P49"
    }

    private var liveMembraneTintRGB: (r: Double, g: Double, b: Double) {
        let r = Double(max(store.madrixRed, store.madrixWhite)) / 255.0
        let g = Double(max(store.madrixGreen, store.madrixWhite)) / 255.0
        let b = Double(max(store.madrixBlue, store.madrixWhite)) / 255.0
        return (r, g, b)
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                // 1. Unified MADRIX Master Control Deck
                VStack(spacing: 14) {
                    HStack(spacing: 10) {
                        UMXTag(text: isBlackout ? "BLACKOUT" : "ACTIVE · \(activePresetKey)", variant: isBlackout ? .error : .accent)
                        Text("MADRIX 5 // 天幕灯膜总控")
                            .font(ConsoleTheme.heading(16, weight: .bold))
                            .foregroundStyle(ConsoleTheme.white)

                        Spacer()

                        Button("纯白常亮 (S1P49)") {
                            store.selectMadrixPreset("S1P49", fallbackIdx: 48)
                            store.runShowroomMacro("madrix.color_reset", toastMessage: "灯膜已切换至纯白常亮")
                            store.madrixRed = 255; store.madrixGreen = 255; store.madrixBlue = 255; store.madrixWhite = 255
                        }
                        .buttonStyle(UMXButtonStyle(variant: .primary, compact: true))

                        Button("原色滤镜复位") {
                            store.madrixRed = 255; store.madrixGreen = 255; store.madrixBlue = 255; store.madrixWhite = 255
                            store.runShowroomMacro("madrix.color_reset", toastMessage: "已复位灯膜 8 通道原色滤镜")
                        }
                        .buttonStyle(UMXButtonStyle(variant: .secondary, compact: true))

                        Button(isBlackout ? "解除黑场" : "灯膜黑场") {
                            store.setMadrixFader(type: "blackout", value: !isBlackout)
                        }
                        .buttonStyle(UMXButtonStyle(variant: isBlackout ? .accent : .danger, compact: true))
                    }

                    // Dual Precision Sliders (Brightness + Speed with Quick Multipliers)
                    HStack(spacing: 20) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("灯膜总亮度 MASTER")
                                    .font(ConsoleTheme.data(11, weight: .bold))
                                    .foregroundStyle(ConsoleTheme.textSecondary)
                                Spacer()
                                Text("\(Int((masterVal / 255.0) * 100))%")
                                    .font(ConsoleTheme.data(12, weight: .bold))
                                    .foregroundStyle(ConsoleTheme.neonGreen)
                            }
                            UMXSlider(
                                value: $masterVal,
                                range: 1...255,
                                step: 1,
                                fillColor: ConsoleTheme.neonGreen,
                                onEditingChanged: { editing in
                                    draggingMaster = editing
                                    if !editing { masterCooldownUntil = Date().addingTimeInterval(2.5) }
                                },
                                onValueChanged: { v in
                                    let now = Date()
                                    if now.timeIntervalSince(lastMasterSentAt) >= 0.15 {
                                        lastMasterSentAt = now
                                        store.setMadrixFader(type: "master", value: max(1, Int(v.rounded())))
                                    }
                                },
                                onEditingEnded: {
                                    masterCooldownUntil = Date().addingTimeInterval(2.5)
                                    store.setMadrixFader(type: "master", value: max(1, Int(masterVal.rounded())))
                                }
                            )
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text("光效流速 SPEED")
                                    .font(ConsoleTheme.data(11, weight: .bold))
                                    .foregroundStyle(ConsoleTheme.textSecondary)
                                Spacer()
                                Text(String(format: "%.1fX", speedVal))
                                    .font(ConsoleTheme.data(12, weight: .bold))
                                    .foregroundStyle(ConsoleTheme.neonGreen)
                                ForEach([("暂停", 0.0), ("0.5X", 0.5), ("1.0X", 1.0), ("2.0X", 2.0)], id: \.0) { label, val in
                                    Button(label) {
                                        speedVal = val
                                        speedCooldownUntil = Date().addingTimeInterval(2.5)
                                        store.setMadrixFader(type: "speed", value: val)
                                    }
                                    .font(ConsoleTheme.data(10, weight: .bold))
                                    .foregroundStyle(abs(speedVal - val) < 0.05 ? ConsoleTheme.black : ConsoleTheme.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .glassCard(
                                        cornerRadius: 4,
                                        fill: abs(speedVal - val) < 0.05 ? ConsoleTheme.neonGreen : ConsoleTheme.g200,
                                        border: abs(speedVal - val) < 0.05 ? ConsoleTheme.neonGreen : ConsoleTheme.g300
                                    )
                                    .buttonStyle(.plain)
                                }
                            }
                            UMXSlider(
                                value: $speedVal,
                                range: 0.0...3.0,
                                step: 0.1,
                                fillColor: ConsoleTheme.neonGreen,
                                onEditingChanged: { editing in
                                    draggingSpeed = editing
                                    if !editing { speedCooldownUntil = Date().addingTimeInterval(2.5) }
                                },
                                onValueChanged: { v in
                                    let now = Date()
                                    if now.timeIntervalSince(lastSpeedSentAt) >= 0.15 {
                                        lastSpeedSentAt = now
                                        let clean = (v * 10).rounded() / 10
                                        store.setMadrixFader(type: "speed", value: clean)
                                    }
                                },
                                onEditingEnded: {
                                    speedCooldownUntil = Date().addingTimeInterval(2.5)
                                    let clean = (speedVal * 10).rounded() / 10
                                    store.setMadrixFader(type: "speed", value: clean)
                                }
                            )
                        }
                    }

                    // Quick Single-Wall & Constant-Lit Zone Bar (S1P49 / S1P100 / S1P91 / S1P81 / S1P71)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("ZONE CONSTANT // 单墙与常亮快捷直达")
                            .font(ConsoleTheme.data(10, weight: .bold))
                            .foregroundStyle(ConsoleTheme.textMuted)
                        HStack(spacing: 8) {
                            ForEach([
                                (slot: 49,  title: "全场全亮",   code: "S1P49"),
                                (slot: 100, title: "纯W柔白",   code: "S1P100"),
                                (slot: 91,  title: "仅前墙常亮", code: "S1P91"),
                                (slot: 81,  title: "仅中顶常亮", code: "S1P81"),
                                (slot: 71,  title: "仅后墙常亮", code: "S1P71"),
                            ], id: \.slot) { item in
                                let active = !isBlackout && activePresetKey == item.code
                                Button {
                                    store.selectMadrixPreset(item.code, fallbackIdx: item.slot - 1)
                                } label: {
                                    VStack(spacing: 2) {
                                        Text(item.title)
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(active ? ConsoleTheme.black : ConsoleTheme.white)
                                            .lineLimit(1)
                                        Text(item.code)
                                            .font(ConsoleTheme.data(9, weight: .bold))
                                            .foregroundStyle(active ? ConsoleTheme.black.opacity(0.75) : ConsoleTheme.textMuted)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .glassCard(
                                        cornerRadius: ConsoleTheme.radiusControl,
                                        fill: active ? ConsoleTheme.neonGreen : ConsoleTheme.black,
                                        border: active ? ConsoleTheme.neonGreen : ConsoleTheme.divider
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Swatch-First RGBW Color Picker
                    UMXColorPickerView(
                        title: "MEMBRANE COLOR // 灯膜精准 RGBW 调色",
                        subtitle: "10 款快捷主题色直达 · 下方 51 款天幕与墙面预览实时同步颜色与流速",
                        showWhiteChannel: true,
                        defaultExpanded: false,
                        red: $store.madrixRed,
                        green: $store.madrixGreen,
                        blue: $store.madrixBlue,
                        white: $store.madrixWhite
                    ) { r, g, b, w in
                        store.setMadrixColor(r: r, g: g, b: b, w: w)
                    }
                }
                .padding(16)
                .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)

                // 2. 51 Verified MADRIX Live-Animated Pixel Effects Gallery with Category Filters
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        sectionHeader("PIXEL GALLERY // 51 款天幕与墙面实时预览（含单墙常亮与分区光效）")
                        Spacer()
                    }

                    EffectCategoryFilterBar(
                        categories: MadrixEffectCategory.allCases,
                        selection: $selectedCategory,
                        accent: ConsoleTheme.neonGreen,
                        activeForeground: ConsoleTheme.black
                    ) { $0.rawValue }

                    madrixLiveGallery
                }
            }
            .padding(20)
        }
        .onAppear {
            syncFaders()
            store.fetchMadrixColor()
        }
        .onChange(of: store.gatewayState?.madrix?.master) { _, _ in syncFaders() }
        .onChange(of: store.gatewayState?.madrix?.speed) { _, _ in syncFaders() }
        .onChange(of: madrix?.master) { _, _ in syncFaders() }
        .onChange(of: madrix?.speed) { _, _ in syncFaders() }
        .alert("自定义天幕光效名称", isPresented: Binding(get: { renameTarget != nil }, set: { if !$0 { renameTarget = nil } })) {
            TextField("输入更直观的中文名称", text: $renameDraft)
            Button("取消", role: .cancel) { renameTarget = nil }
            Button("保存") {
                if let target = renameTarget {
                    store.setCustomEffectTitle(renameDraft, for: target.id)
                }
                renameTarget = nil
            }
        } message: {
            if let target = renameTarget {
                Text("默认名称：\(target.defaultTitle)（留空保存可恢复默认）")
            }
        }
    }

    private var madrixLiveGallery: some View {
        let items = MadrixEffectCatalog.items(in: selectedCategory)
        let speedMult = max(0.0, speedVal)
        let tint = liveMembraneTintRGB

        return TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: speedMult < 0.05)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate * max(0.25, speedMult)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 185, maximum: 245), spacing: 12)], spacing: 12) {
                ForEach(items) { item in
                    let isLit = !isBlackout && (activePresetKey == item.key)
                    let cKey = "madrix_\(item.key)"
                    UMXVisualEffectCard(
                        customKey: cKey,
                        defaultTitle: item.title,
                        resolvedTitle: store.effectTitle(for: cKey, fallback: item.title),
                        hasCustomTitle: store.hasCustomEffectTitle(for: cKey),
                        subtitle: item.subtitle,
                        slotCode: item.key,
                        motionBadge: item.badge,
                        isActive: isLit,
                        activeAccent: ConsoleTheme.neonGreen,
                        activeForeground: ConsoleTheme.black,
                        previewAspect: 1.6,
                        onTap: {
                            store.selectMadrixPreset(item.key, fallbackIdx: item.slot - 1)
                        },
                        onRequestRename: {
                            renameDraft = store.effectTitle(for: cKey, fallback: item.title)
                            renameTarget = EffectRenameTarget(id: cKey, defaultTitle: item.title)
                        },
                        onResetTitle: {
                            store.setCustomEffectTitle(nil, for: cKey)
                        }
                    ) { _ in
                        MadrixLivePreview(slot: item.slot, time: t, tintRGB: tint, isActive: isLit)
                    }
                }
            }
        }
    }

    private func syncFaders() {
        let now = Date()
        if !draggingMaster && now >= masterCooldownUntil {
            if let gm = store.gatewayState?.madrix?.master {
                masterVal = max(1, Double(gm))
            } else if let m = madrix?.master {
                masterVal = max(1, m)
            }
        }
        if !draggingSpeed && now >= speedCooldownUntil {
            if let gs = store.gatewayState?.madrix?.speed {
                speedVal = min(3.0, max(0.0, gs))
            } else if !store.useGateway, let s = madrix?.speed {
                speedVal = min(3.0, max(0.0, s))
            }
        }
    }
}

// MARK: - 3. 筒灯射灯 (Downlight & Spotlight: Optical Visual Cards + 15-Color Palette + 10 Live Downlight FX)

private struct SpotlightControlView: View {
    @EnvironmentObject private var store: ConsoleStore
    @State private var renameTarget: EffectRenameTarget?
    @State private var renameDraft: String = ""

    private var liveSpotRGB: (r: Double, g: Double, b: Double) {
        (Double(store.spotRed) / 255.0, Double(store.spotGreen) / 255.0, Double(store.spotBlue) / 255.0)
    }

    var body: some View {
        let activeSpots = (70...79).filter { store.isLightingActive(page: 0, idx: $0) }.count
        let whiteOn = store.isLightingActive(page: 0, idx: 85)
        let zoomWideOn = store.isLightingActive(page: 0, idx: 80)
        let zoomNarrowOn = store.isLightingActive(page: 0, idx: 81)
        let ventOn = store.isLightingActive(page: 0, idx: 88)

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                // 1. Spotlight / Downlight Master Bar
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            UMXTag(text: "ACTIVE \(activeSpots) / 10", variant: activeSpots > 0 ? .accent : .outline)
                            if whiteOn {
                                UMXTag(text: "常白模式 ON", variant: .accent)
                            }
                            if zoomWideOn {
                                UMXTag(text: "广角 WIDE", variant: .accent)
                            } else if zoomNarrowOn {
                                UMXTag(text: "聚光 NARROW", variant: .accent)
                            }
                        }
                        Text("DOWNLIGHT & SPOT // 筒灯射灯总控与光学变焦")
                            .font(ConsoleTheme.heading(17, weight: .bold))
                            .foregroundStyle(ConsoleTheme.white)
                    }

                    Spacer()

                    Button("筒灯全开") {
                        store.setAllSpotlights(on: true)
                    }
                    .buttonStyle(UMXButtonStyle(variant: .primary, compact: true))

                    Button("筒灯全关") {
                        store.setAllSpotlights(on: false)
                    }
                    .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
                }
                .padding(18)
                .glassCard(
                    cornerRadius: ConsoleTheme.radiusCard,
                    fill: ConsoleTheme.g100,
                    border: (activeSpots > 0 || whiteOn) ? ConsoleTheme.neonGreen.opacity(0.6) : ConsoleTheme.divider
                )

                // 2. Spotlight Color & White-Chip Hardware Palette
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        sectionHeader("DOWNLIGHT PALETTE // 筒灯色彩与白光芯片（15 色直达 · 预览光锥实时同步）")
                        Spacer()
                        if !store.lastMatchedSpotColorName.isEmpty {
                            UMXTag(text: "当前：\(store.lastMatchedSpotColorName)", variant: .accent)
                        }
                    }

                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            spotSpecialChip(idx: 15, title: "纯白 W 芯片", subtitle: "暖纯白主照明", hex: "#FFF5E4")
                            spotSpecialChip(idx: 14, title: "全芯 RGBW", subtitle: "最高流明混白", hex: "#FFFFFF")
                            spotSpecialChip(idx: 0, title: "标准白", subtitle: "RGB 标准白", hex: "#E5E7EB")
                        }

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 7), spacing: 10) {
                            ForEach(ShowroomCatalog.titan14Colors.dropFirst(), id: \.offset) { item in
                                let selected = store.lastMatchedSpotColorName == item.name
                                HardwarePaletteSwatchCard(
                                    name: item.name,
                                    hex: item.hex,
                                    isSelected: selected,
                                    isBlack: item.offset == 13
                                ) {
                                    store.selectSpotlightPalette(idx: item.offset, name: item.name, rgb: item.rgb)
                                }
                            }
                        }
                    }
                    .padding(14)
                    .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
                }

                // 3. Live Optical Cards + 10 Downlight FX Presets (Single 20fps Timeline)
                TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    VStack(alignment: .leading, spacing: 20) {
                        // 4 Visual Optical & Base Mode Cards
                        VStack(alignment: .leading, spacing: 10) {
                            sectionHeader("OPTICAL & BASE // 基础照明、光学变焦与出风口暖光")
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200, maximum: 280), spacing: 12)], spacing: 12) {
                                UMXVisualEffectCard(
                                    customKey: "spot_opt_white",
                                    defaultTitle: "全场筒灯常白",
                                    resolvedTitle: store.effectTitle(for: "spot_opt_white", fallback: "全场筒灯常白"),
                                    hasCustomTitle: store.hasCustomEffectTitle(for: "spot_opt_white"),
                                    subtitle: "暖纯白主照明铺满展厅",
                                    slotCode: "BASE",
                                    motionBadge: "常亮主光",
                                    isActive: whiteOn,
                                    activeAccent: ConsoleTheme.neonGreen,
                                    activeForeground: ConsoleTheme.black,
                                    previewAspect: 1.65,
                                    onTap: { store.pressButton(module: .lighting, page: 0, idx: 85) },
                                    onRequestRename: {
                                        renameDraft = store.effectTitle(for: "spot_opt_white", fallback: "全场筒灯常白")
                                        renameTarget = EffectRenameTarget(id: "spot_opt_white", defaultTitle: "全场筒灯常白")
                                    },
                                    onResetTitle: { store.setCustomEffectTitle(nil, for: "spot_opt_white") }
                                ) { _ in
                                    SpotlightLivePreview(mode: .allWhite, time: t, spotRGB: liveSpotRGB, isZoomWide: zoomWideOn, isZoomNarrow: zoomNarrowOn, isActive: whiteOn)
                                }

                                UMXVisualEffectCard(
                                    customKey: "spot_opt_wide",
                                    defaultTitle: "光束放大 · WIDE",
                                    resolvedTitle: store.effectTitle(for: "spot_opt_wide", fallback: "光束放大 · WIDE"),
                                    hasCustomTitle: store.hasCustomEffectTitle(for: "spot_opt_wide"),
                                    subtitle: "64° 广角柔光洗地（互斥）",
                                    slotCode: "ZOOM+",
                                    motionBadge: "广角变焦",
                                    isActive: zoomWideOn,
                                    activeAccent: ConsoleTheme.neonGreen,
                                    activeForeground: ConsoleTheme.black,
                                    previewAspect: 1.65,
                                    onTap: { store.selectExclusiveLighting(page: 0, idx: 80, groupIndices: 80...81) },
                                    onRequestRename: {
                                        renameDraft = store.effectTitle(for: "spot_opt_wide", fallback: "光束放大 · WIDE")
                                        renameTarget = EffectRenameTarget(id: "spot_opt_wide", defaultTitle: "光束放大 · WIDE")
                                    },
                                    onResetTitle: { store.setCustomEffectTitle(nil, for: "spot_opt_wide") }
                                ) { _ in
                                    SpotlightLivePreview(mode: .zoomWide, time: t, spotRGB: liveSpotRGB, isZoomWide: true, isZoomNarrow: false, isActive: zoomWideOn)
                                }

                                UMXVisualEffectCard(
                                    customKey: "spot_opt_narrow",
                                    defaultTitle: "光束缩小 · NARROW",
                                    resolvedTitle: store.effectTitle(for: "spot_opt_narrow", fallback: "光束缩小 · NARROW"),
                                    hasCustomTitle: store.hasCustomEffectTitle(for: "spot_opt_narrow"),
                                    subtitle: "28° 窄束重点聚光（互斥）",
                                    slotCode: "ZOOM-",
                                    motionBadge: "窄束聚光",
                                    isActive: zoomNarrowOn,
                                    activeAccent: ConsoleTheme.neonGreen,
                                    activeForeground: ConsoleTheme.black,
                                    previewAspect: 1.65,
                                    onTap: { store.selectExclusiveLighting(page: 0, idx: 81, groupIndices: 80...81) },
                                    onRequestRename: {
                                        renameDraft = store.effectTitle(for: "spot_opt_narrow", fallback: "光束缩小 · NARROW")
                                        renameTarget = EffectRenameTarget(id: "spot_opt_narrow", defaultTitle: "光束缩小 · NARROW")
                                    },
                                    onResetTitle: { store.setCustomEffectTitle(nil, for: "spot_opt_narrow") }
                                ) { _ in
                                    SpotlightLivePreview(mode: .zoomNarrow, time: t, spotRGB: liveSpotRGB, isZoomWide: false, isZoomNarrow: true, isActive: zoomNarrowOn)
                                }

                                UMXVisualEffectCard(
                                    customKey: "spot_opt_vent",
                                    defaultTitle: "展舱出风口暖光",
                                    resolvedTitle: store.effectTitle(for: "spot_opt_vent", fallback: "展舱出风口暖光"),
                                    hasCustomTitle: store.hasCustomEffectTitle(for: "spot_opt_vent"),
                                    subtitle: "南北展舱顶部琥珀线性灯带",
                                    slotCode: "VENT",
                                    motionBadge: "琥珀暖光",
                                    isActive: ventOn,
                                    activeAccent: ConsoleTheme.neonGreen,
                                    activeForeground: ConsoleTheme.black,
                                    previewAspect: 1.65,
                                    onTap: { store.pressButton(module: .lighting, page: 0, idx: 88) },
                                    onRequestRename: {
                                        renameDraft = store.effectTitle(for: "spot_opt_vent", fallback: "展舱出风口暖光")
                                        renameTarget = EffectRenameTarget(id: "spot_opt_vent", defaultTitle: "展舱出风口暖光")
                                    },
                                    onResetTitle: { store.setCustomEffectTitle(nil, for: "spot_opt_vent") }
                                ) { _ in
                                    SpotlightLivePreview(mode: .airVentWarm, time: t, spotRGB: liveSpotRGB, isZoomWide: zoomWideOn, isZoomNarrow: zoomNarrowOn, isActive: ventOn)
                                }
                            }
                        }

                        // Air Outlet & Cabin Strip Dedicated Color & Dynamic FX Panel (All HC: dian 21409 + dengdai 21411)
                        airOutletColorFxPanel

                        // 10 Downlight Dynamic / Scene Presets (Cue 25..34)
                        VStack(alignment: .leading, spacing: 10) {
                            sectionHeader("DOWNLIGHT FX // 10 组控台筒灯动态与编组灯效（长按卡片可自定义名称）")
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 255), spacing: 12)], spacing: 12) {
                                ForEach(0..<10, id: \.self) { offset in
                                    let idx = 70 + offset
                                    let un = 25 + offset
                                    let cKey = "spot_cue_\(offset)"
                                    let defTitle = String(format: "筒灯灯效 %02d", offset + 1)
                                    let isLit = store.isLightingActive(page: 0, idx: idx)
                                    UMXVisualEffectCard(
                                        customKey: cKey,
                                        defaultTitle: defTitle,
                                        resolvedTitle: store.effectTitle(for: cKey, fallback: defTitle),
                                        hasCustomTitle: store.hasCustomEffectTitle(for: cKey),
                                        subtitle: "控台筒灯动态预设 · Cue \(un)",
                                        slotCode: "CUE \(un)",
                                        motionBadge: isLit ? "动态输出" : "筒灯预设",
                                        isActive: isLit,
                                        activeAccent: ConsoleTheme.neonGreen,
                                        activeForeground: ConsoleTheme.black,
                                        previewAspect: 1.65,
                                        onTap: { store.pressButton(module: .lighting, page: 0, idx: idx) },
                                        onRequestRename: {
                                            renameDraft = store.effectTitle(for: cKey, fallback: defTitle)
                                            renameTarget = EffectRenameTarget(id: cKey, defaultTitle: defTitle)
                                        },
                                        onResetTitle: { store.setCustomEffectTitle(nil, for: cKey) }
                                    ) { _ in
                                        SpotlightLivePreview(
                                            mode: .preset(offset),
                                            time: t,
                                            spotRGB: liveSpotRGB,
                                            isZoomWide: zoomWideOn,
                                            isZoomNarrow: zoomNarrowOn,
                                            isActive: isLit
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
        .alert("自定义筒灯效果名称", isPresented: Binding(get: { renameTarget != nil }, set: { if !$0 { renameTarget = nil } })) {
            TextField("输入更直观的中文名称", text: $renameDraft)
            Button("取消", role: .cancel) { renameTarget = nil }
            Button("保存") {
                if let target = renameTarget {
                    store.setCustomEffectTitle(renameDraft, for: target.id)
                }
                renameTarget = nil
            }
        } message: {
            if let target = renameTarget {
                Text("默认名称：\(target.defaultTitle)（留空保存可恢复默认）")
            }
        }
    }

    private var airOutletColorFxPanel: some View {
        let outletActive = store.isLightingActive(page: 0, idx: 88)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                sectionHeader("AIR OUTLET // 出风口与展舱灯带安全总控")
                Spacer()
                UMXTag(text: "控台稳定性保护模式", variant: .accent)
                Button("开启默认暖光") {
                    store.setOutletPower(on: true)
                }
                .buttonStyle(UMXButtonStyle(variant: .primary, compact: true))

                Button("强制关闭出风口") {
                    store.setOutletPower(on: false)
                }
                .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
            }

            HStack(spacing: 12) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(ConsoleTheme.neonGreen)
                VStack(alignment: .leading, spacing: 3) {
                    Text(outletActive ? "当前状态：出风口暖光运行中（Cue 137 / 0:88）" : "当前状态：出风口已关闭（Cue 137 / 0:88）")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(ConsoleTheme.white)
                    Text("已锁定 WebAPI 编程器直写以防老虎控台 Titan 16.0 进程断连；所有开关均强制同步释放。如需多色/动效，建议后续在控台 Show \"ZT\" 录制独立 Cue 或色盘后再接入。")
                        .font(.system(size: 11))
                        .foregroundStyle(ConsoleTheme.textMuted)
                }
                Spacer()
            }
            .padding(14)
            .glassCard(
                cornerRadius: ConsoleTheme.radiusCard,
                fill: ConsoleTheme.g100,
                border: outletActive ? ConsoleTheme.neonGreen.opacity(0.45) : ConsoleTheme.divider
            )
        }
    }

    private func spotSpecialChip(idx: Int, title: String, subtitle: String, hex: String) -> some View {
        let selected = store.lastMatchedSpotColorName == title
        return Button {
            store.selectSpotlightPalette(idx: idx, name: title, rgb: idx == 0 ? [255, 255, 255] : nil)
        } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(hex: hex))
                    .frame(width: 28, height: 28)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Color.black.opacity(0.25), lineWidth: 1)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(selected ? ConsoleTheme.black : ConsoleTheme.white)
                    Text(subtitle)
                        .font(ConsoleTheme.data(10))
                        .foregroundStyle(selected ? ConsoleTheme.black.opacity(0.75) : ConsoleTheme.textMuted)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(ConsoleTheme.black)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .glassCard(
                cornerRadius: ConsoleTheme.radiusControl,
                fill: selected ? ConsoleTheme.neonGreen : ConsoleTheme.black,
                border: selected ? ConsoleTheme.neonGreen : ConsoleTheme.g300
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 4. 大屏影像 (Screen Visuals: Panoramic Full-Bleed Cropped Previews + Live Chaser + Layer 1/2 Tabs)

private struct ScreenVisualControlView: View {
    @EnvironmentObject private var store: ConsoleStore
    @State private var activeLayerTab: Int = 1 // 1 = Layer 1 背景视觉 (37), 2 = Layer 2 LOGO 叠加 (4)
    @State private var selectedCategory: ArenaClipCategory = .all
    @State private var renameTarget: EffectRenameTarget?
    @State private var renameDraft: String = ""
    @State private var masterVal: Double = 255
    @State private var draggingMaster = false
    @State private var cooldownUntil: Date = .distantPast
    @State private var lastSentAt: Date = .distantPast

    private var arena: ArenaDeviceState? { store.state?.devices?.arena }
    private var activeL1: Int { store.gatewayState?.arena?.activeL1Clip ?? 0 }
    private var activeL2: Int { store.gatewayState?.arena?.activeL2Clip ?? 0 }
    private var isTinted: Bool { store.gatewayState?.arena?.tinted == true }
    private var liveTintRGB: [Int]? {
        guard isTinted, let rgb = store.gatewayState?.arena?.rgb, rgb.count == 3 else { return nil }
        return rgb
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                // 1. Arena Master Control Deck
                VStack(spacing: 14) {
                    HStack(spacing: 10) {
                        UMXTag(text: activeL1 > 0 ? "L1: C\(activeL1)" : "L1 空", variant: activeL1 > 0 ? .purple : .outline)
                        UMXTag(text: activeL2 > 0 ? "L2 LOGO: C\(activeL2)" : "L2 无叠加", variant: activeL2 > 0 ? .accent : .outline)
                        Text("RESOLUME ARENA // 主大屏总控")
                            .font(ConsoleTheme.heading(16, weight: .bold))
                            .foregroundStyle(ConsoleTheme.white)

                        Spacer()

                        Button("原色无染色") {
                            store.resetArenaTint()
                        }
                        .buttonStyle(UMXButtonStyle(variant: !isTinted ? .accent : .secondary, compact: true))

                        Button("清除 LOGO (L2)") {
                            store.clearArenaScreen(layer: 2)
                        }
                        .buttonStyle(UMXButtonStyle(variant: .secondary, compact: true))

                        Button("大屏全清屏") {
                            store.clearArenaScreen(layer: nil)
                        }
                        .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
                    }

                    // Master Opacity Slider
                    HStack(spacing: 16) {
                        Text("大屏总亮度 MASTER")
                            .font(ConsoleTheme.data(11, weight: .bold))
                            .foregroundStyle(ConsoleTheme.textSecondary)

                        UMXSlider(
                            value: $masterVal,
                            range: 0...255,
                            step: 1,
                            fillColor: ConsoleTheme.neonPurple,
                            onEditingChanged: { editing in
                                draggingMaster = editing
                                if !editing { cooldownUntil = Date().addingTimeInterval(2.5) }
                            },
                            onValueChanged: { v in
                                let now = Date()
                                if now.timeIntervalSince(lastSentAt) >= 0.15 {
                                    lastSentAt = now
                                    store.setArenaFader(type: "master", value: v.rounded())
                                }
                            },
                            onEditingEnded: {
                                cooldownUntil = Date().addingTimeInterval(2.5)
                                store.setArenaFader(type: "master", value: masterVal.rounded())
                            }
                        )

                        Text("\(Int((masterVal / 255.0) * 100))%")
                            .font(ConsoleTheme.data(13, weight: .bold))
                            .foregroundStyle(ConsoleTheme.white)
                            .frame(width: 46, alignment: .trailing)
                    }

                    // Pure HTTP 4-Layer Arena Colorize Tint Bar
                    VStack(alignment: .leading, spacing: 8) {
                        Text("4-LAYER COLORIZE // 大屏四层同步染色（预览图实时映射染色效果）")
                            .font(ConsoleTheme.data(10, weight: .bold))
                            .tracking(1.1)
                            .foregroundStyle(ConsoleTheme.textSecondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(ShowroomCatalog.arenaTintSwatches, id: \.name) { sw in
                                    let isReset = sw.rgb == nil
                                    let selected = isReset ? !isTinted : false
                                    Button {
                                        if let rgb = sw.rgb {
                                            store.setArenaColorDirect(r: rgb[0], g: rgb[1], b: rgb[2])
                                        } else {
                                            store.resetArenaTint()
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                .fill(Color(hex: sw.hex))
                                                .frame(width: 14, height: 14)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                        .stroke(Color.white.opacity(0.35), lineWidth: 1)
                                                )
                                            Text(sw.name)
                                                .font(ConsoleTheme.data(11, weight: .bold))
                                                .foregroundStyle(selected ? ConsoleTheme.black : ConsoleTheme.white)
                                        }
                                        .padding(.horizontal, 12)
                                        .frame(height: 34)
                                        .glassCard(
                                            cornerRadius: ConsoleTheme.radiusControl,
                                            fill: selected ? ConsoleTheme.neonGreen : ConsoleTheme.black,
                                            border: selected ? ConsoleTheme.neonGreen : ConsoleTheme.g300
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(16)
                .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)

                // 2. Layer Switcher (Layer 1 Background vs Layer 2 Foreground LOGO Overlay)
                HStack(spacing: 12) {
                    HStack(spacing: 4) {
                        layerTabPill("主屏背景视觉 (Layer 1 · 37)", layer: 1)
                        layerTabPill("前景 LOGO 叠加 (Layer 2 · 4)", layer: 2)
                    }
                    .padding(3)
                    .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)

                    Spacer()

                    if activeLayerTab == 1 && activeL1 > 0 {
                        Button("清空背景层 (L1)") {
                            store.clearArenaScreen(layer: 1)
                        }
                        .buttonStyle(UMXButtonStyle(variant: .ghost, compact: true))
                    } else if activeLayerTab == 2 && activeL2 > 0 {
                        Button("关闭前景叠加 (L2)") {
                            store.clearArenaScreen(layer: 2)
                        }
                        .buttonStyle(UMXButtonStyle(variant: .ghost, compact: true))
                    }
                }

                if activeLayerTab == 1 {
                    EffectCategoryFilterBar(
                        categories: ArenaClipCategory.allCases,
                        selection: $selectedCategory,
                        accent: ConsoleTheme.neonPurple,
                        activeForeground: ConsoleTheme.white
                    ) { $0.rawValue }
                }

                // 3. Panoramic Full-Bleed Clip Gallery (Single 20fps Timeline for Chaser / Shimmer)
                TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    if activeLayerTab == 1 {
                        layer1Gallery(time: t)
                    } else {
                        layer2Gallery(time: t)
                    }
                }
            }
            .padding(20)
        }
        .onAppear {
            if let m = arena?.master { masterVal = m }
            store.prefetchMissingArenaThumbnailsIfNeeded()
        }
        .onChange(of: arena?.master) { _, newVal in
            if !draggingMaster && Date() >= cooldownUntil, let m = newVal { masterVal = m }
        }
        .alert("自定义大屏素材名称", isPresented: Binding(get: { renameTarget != nil }, set: { if !$0 { renameTarget = nil } })) {
            TextField("输入更直观的中文名称", text: $renameDraft)
            Button("取消", role: .cancel) { renameTarget = nil }
            Button("保存") {
                if let target = renameTarget {
                    store.setCustomEffectTitle(renameDraft, for: target.id)
                }
                renameTarget = nil
            }
        } message: {
            if let target = renameTarget {
                Text("默认名称：\(target.defaultTitle)（留空保存可恢复默认）")
            }
        }
    }

    private func layerTabPill(_ title: String, layer: Int) -> some View {
        let active = activeLayerTab == layer
        return Button {
            activeLayerTab = layer
        } label: {
            Text(title)
                .font(ConsoleTheme.label(12, weight: .bold))
                .foregroundStyle(active ? ConsoleTheme.white : ConsoleTheme.textSecondary)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(active ? ConsoleTheme.neonPurple : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }

    private func resolveArenaRawImage(for key: String) -> UIImage? {
        if let uri = arena?.thumbs?[key], let img = ThumbnailCache.shared.image(forKey: "ar_\(key)", dataURI: uri) {
            return img
        }
        if let data = store.directArenaThumbnails[key] {
            return UIImage(data: data)
        }
        return nil
    }

    private func layer1Gallery(time: Double) -> some View {
        let mod = store.state?.moduleState(for: .arena)
        let items = ArenaEffectCatalog.layer1Items(in: selectedCategory)

        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 225, maximum: 310), spacing: 12)], spacing: 12) {
            ForEach(items) { item in
                let idx = item.clip - 1
                let isLit = store.useGateway
                    ? (activeL1 == item.clip)
                    : (mod?.isLit(page: 0, idx: idx) == true)
                let cKey = "arena_\(item.key)"
                let rawImg = resolveArenaRawImage(for: item.key)

                UMXVisualEffectCard(
                    customKey: cKey,
                    defaultTitle: item.title,
                    resolvedTitle: store.effectTitle(for: cKey, fallback: item.title),
                    hasCustomTitle: store.hasCustomEffectTitle(for: cKey),
                    subtitle: item.subtitle,
                    slotCode: "C\(item.clip)",
                    motionBadge: item.badge,
                    isActive: isLit,
                    activeAccent: ConsoleTheme.neonPurple,
                    activeForeground: ConsoleTheme.white,
                    previewAspect: 2.4,
                    onTap: {
                        store.selectArenaClip(layer: 1, clip: item.clip, fallbackIdx: idx)
                    },
                    onRequestRename: {
                        renameDraft = store.effectTitle(for: cKey, fallback: item.title)
                        renameTarget = EffectRenameTarget(id: cKey, defaultTitle: item.title)
                    },
                    onResetTitle: {
                        store.setCustomEffectTitle(nil, for: cKey)
                    }
                ) { _ in
                    ArenaLivePreview(meta: item, rawImage: rawImg, time: time, tintRGB: liveTintRGB, isActive: isLit)
                }
            }
        }
    }

    private func layer2Gallery(time: Double) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 245, maximum: 340), spacing: 14)], spacing: 14) {
            ForEach(ArenaEffectCatalog.layer2) { item in
                let isLit = activeL2 == item.clip
                let cKey = "arena_\(item.key)"
                let rawImg = resolveArenaRawImage(for: item.key)

                UMXVisualEffectCard(
                    customKey: cKey,
                    defaultTitle: item.title,
                    resolvedTitle: store.effectTitle(for: cKey, fallback: item.title),
                    hasCustomTitle: store.hasCustomEffectTitle(for: cKey),
                    subtitle: item.subtitle,
                    slotCode: item.key,
                    motionBadge: item.badge,
                    isActive: isLit,
                    activeAccent: ConsoleTheme.neonGreen,
                    activeForeground: ConsoleTheme.black,
                    previewAspect: 2.2,
                    onTap: {
                        store.selectArenaClip(layer: 2, clip: item.clip, fallbackIdx: nil)
                    },
                    onRequestRename: {
                        renameDraft = store.effectTitle(for: cKey, fallback: item.title)
                        renameTarget = EffectRenameTarget(id: cKey, defaultTitle: item.title)
                    },
                    onResetTitle: {
                        store.setCustomEffectTitle(nil, for: cKey)
                    }
                ) { _ in
                    ArenaLivePreview(meta: item, rawImage: rawImg, time: time, tintRGB: liveTintRGB, isActive: isLit)
                }
            }
        }
    }
}

// MARK: - 5. 烟雾氛围 (Fog & Wind: 7 Direct Level Cards + Live Safety Countdown + Auto-Off Config)

private struct FogAtmosphereControlView: View {
    @EnvironmentObject private var store: ConsoleStore

    private let fogStops: [(label: String, subtitle: String, pct: Int)] = [
        ("关闭", "OFF", 0),
        ("5%", "微雾", 5),
        ("10%", "轻雾", 10),
        ("15%", "标准", 15),
        ("20%", "浓雾", 20),
        ("50%", "演出", 50),
        ("100%", "满载", 100),
    ]

    @State private var nowTick: Date = Date()
    private let countdownTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var activeFogPct: Int {
        if store.useGateway, let lvl = store.gatewayState?.titan?.activeFogLevel {
            return lvl
        }
        let map: [(Int, Int)] = [(95, 100), (94, 50), (93, 20), (92, 15), (91, 10), (90, 5)]
        for (idx, pct) in map where store.isLightingActive(page: 0, idx: idx) {
            return pct
        }
        return 0
    }

    private var remainingCountdownText: String? {
        guard activeFogPct > 0, let shutoffMs = store.gatewayState?.titan?.fogShutoffAt else { return nil }
        let remainSec = max(0, Int((shutoffMs / 1000.0) - nowTick.timeIntervalSince1970))
        return String(format: "%02d:%02d", remainSec / 60, remainSec % 60)
    }

    var body: some View {
        let wind5On = store.isLightingActive(page: 0, idx: 97)
        let wind10On = store.isLightingActive(page: 0, idx: 98)
        let isAnyRunning = activeFogPct > 0 || wind5On || wind10On
        let currentAutoOffSec = store.gatewayState?.titan?.fogAutoOffSeconds ?? 180

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                // 1. Hero Status, Safety Countdown & Emergency Stop Card
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            UMXTag(
                                text: isAnyRunning ? "FOG ACTIVE" : "FOG IDLE",
                                variant: isAnyRunning ? .accent : .outline
                            )
                            if let remain = remainingCountdownText {
                                UMXTag(text: "安全自动停烟 \(remain)", variant: .purple)
                            }
                            if wind5On || wind10On {
                                UMXTag(text: wind10On ? "低风 10 运行中" : "低风 5 运行中", variant: .default)
                            }
                        }
                        Text(
                            activeFogPct > 0
                                ? "当前输出雾量：\(activeFogPct)%"
                                : ((wind5On || wind10On) ? "当前模式：静音低风散雾" : "当前状态：已停止喷烟")
                        )
                        .font(ConsoleTheme.heading(20, weight: .bold))
                        .foregroundStyle(ConsoleTheme.white)
                    }

                    Spacer()

                    Button("立即停止喷烟") {
                        store.stopAllFog()
                    }
                    .buttonStyle(UMXButtonStyle(variant: .danger))
                }
                .padding(18)
                .glassCard(
                    cornerRadius: ConsoleTheme.radiusCard,
                    fill: ConsoleTheme.g100,
                    border: isAnyRunning ? ConsoleTheme.neonGreen : ConsoleTheme.divider
                )

                // 2. 7 Direct Tactile Fog Output Cards
                VStack(alignment: .leading, spacing: 12) {
                    sectionHeader("FOG OUTPUT // 6 档雾量一键直选（单选互斥）")

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 7), spacing: 10) {
                        ForEach(fogStops, id: \.pct) { stop in
                            let selected = activeFogPct == stop.pct
                            let isHigh = stop.pct >= 50
                            Button {
                                store.setFogLevelDirect(stop.pct)
                            } label: {
                                VStack(spacing: 8) {
                                    Text(stop.label)
                                        .font(.system(size: 20, weight: .bold, design: .monospaced))
                                        .foregroundStyle(selected ? ConsoleTheme.black : (isHigh ? ConsoleTheme.error : ConsoleTheme.white))
                                    Text(stop.subtitle)
                                        .font(ConsoleTheme.data(11, weight: .bold))
                                        .foregroundStyle(selected ? ConsoleTheme.black.opacity(0.75) : ConsoleTheme.textMuted)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 88)
                                .glassCard(
                                    cornerRadius: ConsoleTheme.radiusCard,
                                    fill: selected ? ConsoleTheme.neonGreen : ConsoleTheme.g100,
                                    border: selected ? ConsoleTheme.neonGreen : (isHigh ? ConsoleTheme.error.opacity(0.45) : ConsoleTheme.divider)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // 3. Bottom Row: Quiet Low-Wind Dispersion + Safety Auto-Off Timer
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader("QUIET LOW-WIND // 静音低风散雾")
                        HStack(spacing: 12) {
                            let w5 = ResolvedControl(module: .lighting, page: 0, idx: 97, title: "低风 5", subtitle: "静音微风", isLit: wind5On, isDanger: false)
                            let w10 = ResolvedControl(module: .lighting, page: 0, idx: 98, title: "低风 10", subtitle: "标准散雾", isLit: wind10On, isDanger: false)
                            UMXControlTile(control: w5, compact: true) {
                                store.selectExclusiveLighting(page: 0, idx: 97, groupIndices: 90...98)
                            }
                            UMXControlTile(control: w10, compact: true) {
                                store.selectExclusiveLighting(page: 0, idx: 98, groupIndices: 90...98)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader("SAFETY TIMER // 自动停烟安全保护")
                        HStack(spacing: 8) {
                            ForEach([(60, "1 分钟"), (180, "3 分钟"), (300, "5 分钟"), (600, "10 分钟")], id: \.0) { sec, title in
                                let selected = currentAutoOffSec == sec
                                Button {
                                    store.setFogAutoOff(seconds: sec)
                                } label: {
                                    Text(title)
                                        .font(ConsoleTheme.data(12, weight: .bold))
                                        .foregroundStyle(selected ? ConsoleTheme.black : ConsoleTheme.white)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 76)
                                        .glassCard(
                                            cornerRadius: ConsoleTheme.radiusCard,
                                            fill: selected ? ConsoleTheme.neonGreen : ConsoleTheme.g100,
                                            border: selected ? ConsoleTheme.neonGreen : ConsoleTheme.divider
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(20)
        }
        .onReceive(countdownTimer) { now in
            nowTick = now
        }
    }
}

// MARK: - Shared UMX Hardware Components

private struct HardwarePaletteSwatchCard: View {
    let name: String
    let hex: String
    let isSelected: Bool
    var isBlack: Bool = false
    let action: () -> Void

    private var isLight: Bool {
        let lower = hex.lowercased()
        return lower == "#ffffff" || lower == "#dafc08" || lower == "#facc15" || lower == "#00e5ff" || lower == "#00e650"
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                        .fill(isBlack ? ConsoleTheme.black : Color(hex: hex))
                        .frame(height: 38)
                        .overlay(
                            RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                                .stroke(
                                    isSelected ? ConsoleTheme.neonGreen : (isBlack ? ConsoleTheme.g400 : Color.white.opacity(0.2)),
                                    lineWidth: isSelected ? 3 : 1
                                )
                        )

                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .black))
                            .foregroundStyle(isLight ? ConsoleTheme.black : ConsoleTheme.white)
                    }
                }

                Text(name)
                    .font(ConsoleTheme.data(11, weight: isSelected ? .bold : .regular))
                    .foregroundStyle(isSelected ? ConsoleTheme.neonGreen : ConsoleTheme.textSecondary)
                    .lineLimit(1)
            }
            .padding(6)
            .glassCard(
                cornerRadius: ConsoleTheme.radiusControl,
                fill: isSelected ? ConsoleTheme.g200 : ConsoleTheme.black,
                border: isSelected ? ConsoleTheme.neonGreen.opacity(0.7) : ConsoleTheme.divider
            )
        }
        .buttonStyle(.plain)
    }
}

private func sectionHeader(_ text: String) -> some View {
    Text(text)
        .font(ConsoleTheme.data(11, weight: .bold))
        .tracking(1.4)
        .foregroundStyle(ConsoleTheme.textSecondary)
}

private struct UMXControlTile: View {
    let control: ResolvedControl
    var compact: Bool = false
    let action: () -> Void

    private var borderColor: Color {
        if control.isLit { return ConsoleTheme.neonGreen }
        if control.isDanger { return ConsoleTheme.error.opacity(0.45) }
        return ConsoleTheme.divider
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: compact ? 8 : 12) {
                HStack {
                    if let sub = control.subtitle {
                        Text(sub)
                            .font(ConsoleTheme.data(10, weight: .bold))
                            .foregroundStyle(control.isLit ? ConsoleTheme.black : ConsoleTheme.textMuted)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: ConsoleTheme.radiusSubtle, style: .continuous)
                                    .fill(control.isLit ? ConsoleTheme.neonGreen : ConsoleTheme.g200)
                            )
                    }
                    Spacer()
                    HStack(spacing: 5) {
                        Rectangle()
                            .fill(control.isLit ? ConsoleTheme.neonGreen : (control.isDanger ? ConsoleTheme.error : ConsoleTheme.g400))
                            .frame(width: 6, height: 6)
                        Text(control.isLit ? "ON" : "IDLE")
                            .font(ConsoleTheme.data(9, weight: .bold))
                            .foregroundStyle(control.isLit ? ConsoleTheme.neonGreen : ConsoleTheme.textMuted)
                    }
                }

                if !compact { Spacer(minLength: 4) }

                Text(control.title)
                    .font(.system(size: compact ? 14 : 16, weight: .bold))
                    .foregroundStyle(control.isDanger && !control.isLit ? ConsoleTheme.error : ConsoleTheme.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(compact ? 12 : 15)
            .frame(maxWidth: .infinity, minHeight: compact ? 70 : 96, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusCard, style: .continuous)
                    .fill(control.isLit ? ConsoleTheme.g200 : ConsoleTheme.g100)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusCard, style: .continuous)
                    .stroke(borderColor, lineWidth: control.isLit ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}
