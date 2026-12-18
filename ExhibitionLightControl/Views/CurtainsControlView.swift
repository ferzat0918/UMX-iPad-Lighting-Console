import SwiftUI

struct CurtainsControlView: View {
    @EnvironmentObject private var store: ConsoleStore
    @ObservedObject var ha: HomeAssistantService
    @State private var selectedWing: HABlindSide? = nil

    var body: some View {
        ZStack {
            if let wing = selectedWing {
                wingDetailView(for: wing)
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .trailing).combined(with: .opacity)
                    ))
            } else {
                mainOverviewView
                    .transition(.asymmetric(
                        insertion: .move(edge: .leading).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .animation(.easeInOut(duration: 0.24), value: selectedWing)
        .onAppear {
            if ha.status != .connected && ha.status != .demo && !ha.token.isEmpty {
                ha.connect()
            }
        }
    }

    // MARK: - Main Smart Curtains Overview (No 18-Card Clutter; Only Scenes + Left/Right Wing Cards)

    private var mainOverviewView: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                headerTelemetryBar

                if let orch = ha.orchestration {
                    orchestrationStatusBanner(orch)
                }

                if !ha.status.isOnline && ha.blinds.isEmpty {
                    disconnectedPlaceholder
                } else {
                    quickScenesSection
                    zoneWingCardsSection
                }
            }
            .padding(20)
        }
    }

    // MARK: - Wing Detail Page (9 Individual Blinds for Left or Right Wing)

    private func wingDetailView(for wing: HABlindSide) -> some View {
        let wingBlinds = wing == .left ? ha.leftBlinds : ha.rightBlinds
        let dayAvg = averagePosition(for: wingBlinds, layer: .day)
        let nightAvg = averagePosition(for: wingBlinds, layer: .night)

        return ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                // Top Return + Wing Switcher Bar
                HStack(spacing: 12) {
                    Button {
                        selectedWing = nil
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 12, weight: .bold))
                            Text("返回窗帘总览")
                        }
                    }
                    .buttonStyle(UMXButtonStyle(variant: .secondary, compact: true))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(wing == .left ? "LEFT WING // 左侧独立窗帘" : "RIGHT WING // 右侧独立窗帘") (\(wingBlinds.count)扇)")
                            .font(ConsoleTheme.heading(16, weight: .bold))
                            .tracking(1.2)
                            .foregroundStyle(ConsoleTheme.white)
                        Text("\(wingBlinds.count) 扇双层蜂巢帘 · 日帘均值 \(dayAvg)% · 夜帘均值 \(nightAvg)%")
                            .font(ConsoleTheme.data(11))
                            .foregroundStyle(ConsoleTheme.textSecondary)
                    }

                    Spacer()

                    // Quick Wing Switcher
                    HStack(spacing: 4) {
                        ForEach(HABlindSide.allCases) { side in
                            let active = side == wing
                            Button {
                                selectedWing = side
                            } label: {
                                Text(side.title)
                                    .font(ConsoleTheme.data(11, weight: .bold))
                                    .foregroundStyle(active ? ConsoleTheme.black : ConsoleTheme.textSecondary)
                                    .padding(.horizontal, 12)
                                    .frame(height: 30)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(active ? ConsoleTheme.neonGreen : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: ConsoleTheme.divider)
                }
                .padding(16)
                .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)

                if let orch = ha.orchestration {
                    orchestrationStatusBanner(orch)
                }

                // Compact Batch Bar for Current Wing
                HStack(spacing: 16) {
                    HStack(spacing: 8) {
                        Text("本侧日帘")
                            .font(ConsoleTheme.data(12, weight: .bold))
                            .foregroundStyle(ConsoleTheme.neonGreen)
                        compactActionButton("全升", icon: "chevron.up", accent: ConsoleTheme.neonGreen) {
                            store.controlCurtainGroup(side: wing, layer: .day, action: .open)
                        }
                        compactActionButton("停", icon: "stop.fill", accent: ConsoleTheme.silver) {
                            store.controlCurtainGroup(side: wing, layer: .day, action: .stop)
                        }
                        compactActionButton("全降", icon: "chevron.down", accent: ConsoleTheme.silver) {
                            store.controlCurtainGroup(side: wing, layer: .day, action: .close)
                        }
                    }

                    Rectangle().fill(ConsoleTheme.divider).frame(width: 1, height: 26)

                    HStack(spacing: 8) {
                        Text("本侧夜帘")
                            .font(ConsoleTheme.data(12, weight: .bold))
                            .foregroundStyle(ConsoleTheme.neonPurple)
                        compactActionButton("全升", icon: "chevron.up", accent: ConsoleTheme.neonPurple) {
                            store.controlCurtainGroup(side: wing, layer: .night, action: .open)
                        }
                        compactActionButton("停", icon: "stop.fill", accent: ConsoleTheme.silver) {
                            store.controlCurtainGroup(side: wing, layer: .night, action: .stop)
                        }
                        compactActionButton("全降", icon: "chevron.down", accent: ConsoleTheme.silver) {
                            store.controlCurtainGroup(side: wing, layer: .night, action: .close)
                        }
                    }

                    Spacer()
                }
                .padding(14)
                .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)

                // 9 Individual Blind Cards for Selected Wing
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 340, maximum: 520), spacing: 14)], spacing: 14) {
                    ForEach(wingBlinds) { blind in
                        BlindUnitCard(blind: blind)
                    }
                }
            }
            .padding(20)
        }
    }

    // MARK: - Top Telemetry Strip

    private var headerTelemetryBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                Rectangle()
                    .fill(ha.status.isOnline ? ConsoleTheme.neonGreen : ConsoleTheme.error)
                    .frame(width: 6, height: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text("HOME ASSISTANT // 智能遮阳系统")
                        .font(ConsoleTheme.data(11, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(ConsoleTheme.white)
                    Text("\(ha.status.label) · \(ha.blinds.count) 扇双层蜂巢帘 · 日帘均值 \(ha.averageDayPosition)% · 夜帘均值 \(ha.averageNightPosition)%")
                        .font(ConsoleTheme.data(11))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                }
            }

            Spacer()

            // FP400 Presence & Illuminance Pill
            if ha.fp400.occupied != nil || ha.fp400.illuminanceLux != nil {
                HStack(spacing: 10) {
                    if let occupied = ha.fp400.occupied {
                        HStack(spacing: 6) {
                            Rectangle()
                                .fill(occupied ? ConsoleTheme.neonGreen : ConsoleTheme.g500)
                                .frame(width: 6, height: 6)
                            Text(occupied ? "门口有人" : "门口无人")
                                .font(ConsoleTheme.data(11, weight: .bold))
                                .foregroundStyle(occupied ? ConsoleTheme.neonGreen : ConsoleTheme.textSecondary)
                        }
                    }
                    if let lux = ha.fp400.illuminanceLux {
                        Rectangle()
                            .fill(ConsoleTheme.divider)
                            .frame(width: 1, height: 14)
                        HStack(spacing: 4) {
                            Image(systemName: "sun.max.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(ConsoleTheme.silver)
                            Text("\(Int(lux.rounded())) LX")
                                .font(ConsoleTheme.data(11, weight: .bold))
                                .foregroundStyle(ConsoleTheme.white)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: ConsoleTheme.divider)
            }

            Button {
                ha.refresh()
                store.showToast("已刷新窗帘实时状态")
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                    Text("刷新")
                }
            }
            .buttonStyle(UMXButtonStyle(variant: .secondary, compact: true))

            Button("连接设置") {
                store.destination = .engineering
            }
            .buttonStyle(UMXButtonStyle(variant: .ghost, compact: true))
        }
        .padding(16)
        .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
    }

    // MARK: - Disconnected State

    private var disconnectedPlaceholder: some View {
        VStack(spacing: 18) {
            Image(systemName: "blinds.horizontal.closed")
                .font(.system(size: 42, weight: .bold))
                .foregroundStyle(ConsoleTheme.textMuted)

            VStack(spacing: 6) {
                Text("HOME ASSISTANT 未连接")
                    .font(ConsoleTheme.heading(18, weight: .bold))
                    .tracking(1.6)
                    .foregroundStyle(ConsoleTheme.white)
                Text("请确认局域网可访问 \(ha.baseURL) 并已配置长期访问令牌")
                    .font(ConsoleTheme.data(12))
                    .foregroundStyle(ConsoleTheme.textSecondary)
            }

            HStack(spacing: 12) {
                Button(ha.isScanning ? "正在扫描局域网..." : "扫描局域网 HA") {
                    ha.scanLAN(promptIfFound: true, ignoreExclusions: true)
                }
                .buttonStyle(UMXButtonStyle(variant: .accent))
                .disabled(ha.isScanning)

                if !ha.token.isEmpty {
                    Button("重新连接") {
                        ha.connect()
                    }
                    .buttonStyle(UMXButtonStyle(variant: .secondary))
                }

                Button("手动配置") {
                    store.destination = .engineering
                }
                .buttonStyle(UMXButtonStyle(variant: .secondary))

                Button("演示模式") {
                    ha.enterDemoMode()
                }
                .buttonStyle(UMXButtonStyle(variant: .ghost))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 64)
        .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
    }

    // MARK: - Closed-Loop Orchestration Status Banner

    private func orchestrationStatusBanner(_ orch: CurtainOrchestrationStatus) -> some View {
        let accent: Color = {
            if orch.isWarning { return ConsoleTheme.error }
            switch orch.phase {
            case .succeeded: return ConsoleTheme.neonGreen
            case .stopped: return ConsoleTheme.silver
            case .remediating: return ConsoleTheme.neonPurple
            default: return ConsoleTheme.neonGreen
            }
        }()

        return HStack(spacing: 12) {
            if orch.isRunning {
                ProgressView()
                    .tint(accent)
                    .scaleEffect(0.85)
            } else {
                Image(systemName: orch.isWarning ? "exclamationmark.triangle.fill" : (orch.phase == .succeeded ? "checkmark.circle.fill" : "stop.circle.fill"))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(accent)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("闭环控制 // \(orch.title)")
                        .font(ConsoleTheme.data(11, weight: .bold))
                        .tracking(1.0)
                        .foregroundStyle(accent)
                    if orch.totalCount > 0 {
                        Text("\(orch.completedCount)/\(orch.totalCount) 扇")
                            .font(ConsoleTheme.data(10, weight: .bold))
                            .foregroundStyle(ConsoleTheme.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(ConsoleTheme.g200))
                    }
                }
                Text(orch.detail)
                    .font(ConsoleTheme.data(11))
                    .foregroundStyle(ConsoleTheme.textSecondary)
            }

            Spacer()

            if orch.isRunning {
                Button("立即急停") {
                    store.stopAllCurtains()
                }
                .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
            } else {
                Button {
                    ha.dismissOrchestrationBanner()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(UMXButtonStyle(variant: .ghost, compact: true))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.black, border: accent.opacity(0.65))
    }

    // MARK: - 1. Quick Exhibition Curtain Scenes

    private var quickScenesSection: some View {
        let count = max(ha.blinds.count, 1)
        return VStack(alignment: .leading, spacing: 12) {
            sectionTitle("EXHIBITION SCENES // 展厅一键遮阳模式（状态感知 · 到位复检）")

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                scenePresetButton(
                    code: "MODE-01",
                    title: "全通透采光",
                    subtitle: "\(count)扇 日帘+夜帘全升露玻璃",
                    icon: "sun.max.fill",
                    accent: ConsoleTheme.neonGreen
                ) {
                    store.applyCurtainPreset(.allOpen)
                }

                scenePresetButton(
                    code: "MODE-02",
                    title: "柔光迎宾",
                    subtitle: "\(count)扇 透光日帘铺满 · 闭环复检",
                    icon: "sun.haze.fill",
                    accent: ConsoleTheme.silver
                ) {
                    store.applyCurtainPreset(.softDaylight)
                }

                scenePresetButton(
                    code: "MODE-03",
                    title: "全遮光演艺",
                    subtitle: "\(count)扇 遮光夜帘铺满 · 闭环复检",
                    icon: "moon.stars.fill",
                    accent: ConsoleTheme.neonPurple
                ) {
                    store.applyCurtainPreset(.fullBlackout)
                }

                scenePresetButton(
                    code: "E-STOP",
                    title: "全部急停",
                    subtitle: "中止闭环复检并急停全部电机",
                    icon: "stop.fill",
                    accent: ConsoleTheme.error
                ) {
                    store.stopAllCurtains()
                }
            }
        }
    }

    private func scenePresetButton(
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
                        .tracking(1.0)
                        .foregroundStyle(accent)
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
                        .font(ConsoleTheme.data(10))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                        .lineLimit(1)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: accent.opacity(0.55))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 2. Left & Right Wing Cards (Tap Card to Drill Into Individual Blinds)

    private var zoneWingCardsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("WING ZONES // 左右分区窗帘（点击卡片进入单扇独立控制）")

            HStack(spacing: 16) {
                wingEntryCard(side: .left, blinds: ha.leftBlinds)
                wingEntryCard(side: .right, blinds: ha.rightBlinds)
            }
        }
    }

    private func wingEntryCard(side: HABlindSide, blinds: [HABlindPair]) -> some View {
        let dayAvg = averagePosition(for: blinds, layer: .day)
        let nightAvg = averagePosition(for: blinds, layer: .night)

        return VStack(alignment: .leading, spacing: 16) {
            // Clickable Header -> Navigate into 9 individual blinds
            Button {
                selectedWing = side
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                            .fill(side == .left ? ConsoleTheme.neonGreen : ConsoleTheme.g200)
                            .frame(width: 44, height: 44)
                        Image(systemName: "blinds.horizontal.closed")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(side == .left ? ConsoleTheme.black : ConsoleTheme.white)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(side == .left ? "左侧窗帘" : "右侧窗帘")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(ConsoleTheme.white)
                        Text("\(side == .left ? "LEFT WING" : "RIGHT WING") · \(blinds.count) 扇 · 日 \(dayAvg)% / 夜 \(nightAvg)%")
                            .font(ConsoleTheme.data(11, weight: .bold))
                            .foregroundStyle(ConsoleTheme.textSecondary)
                    }

                    Spacer()

                    HStack(spacing: 6) {
                        Text("单扇控制")
                            .font(ConsoleTheme.data(11, weight: .bold))
                            .foregroundStyle(ConsoleTheme.neonGreen)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(ConsoleTheme.neonGreen)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: ConsoleTheme.neonGreen.opacity(0.6))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Rectangle().fill(ConsoleTheme.divider).frame(height: 1)

            // Day Layer Group Row
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("日帘 (纱)")
                        .font(ConsoleTheme.data(12, weight: .bold))
                        .foregroundStyle(ConsoleTheme.neonGreen)
                    Text("均值 \(dayAvg)%")
                        .font(ConsoleTheme.data(10))
                        .foregroundStyle(ConsoleTheme.textMuted)
                }
                .frame(width: 72, alignment: .leading)

                Spacer()

                compactActionButton("全升", icon: "chevron.up", accent: ConsoleTheme.neonGreen) {
                    store.controlCurtainGroup(side: side, layer: .day, action: .open)
                }
                compactActionButton("停", icon: "stop.fill", accent: ConsoleTheme.silver) {
                    store.controlCurtainGroup(side: side, layer: .day, action: .stop)
                }
                compactActionButton("全降", icon: "chevron.down", accent: ConsoleTheme.silver) {
                    store.controlCurtainGroup(side: side, layer: .day, action: .close)
                }
            }

            Rectangle().fill(ConsoleTheme.divider).frame(height: 1)

            // Night Layer Group Row
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("夜帘 (遮)")
                        .font(ConsoleTheme.data(12, weight: .bold))
                        .foregroundStyle(ConsoleTheme.neonPurple)
                    Text("均值 \(nightAvg)%")
                        .font(ConsoleTheme.data(10))
                        .foregroundStyle(ConsoleTheme.textMuted)
                }
                .frame(width: 72, alignment: .leading)

                Spacer()

                compactActionButton("全升", icon: "chevron.up", accent: ConsoleTheme.neonPurple) {
                    store.controlCurtainGroup(side: side, layer: .night, action: .open)
                }
                compactActionButton("停", icon: "stop.fill", accent: ConsoleTheme.silver) {
                    store.controlCurtainGroup(side: side, layer: .night, action: .stop)
                }
                compactActionButton("全降", icon: "chevron.down", accent: ConsoleTheme.silver) {
                    store.controlCurtainGroup(side: side, layer: .night, action: .close)
                }
            }

            // Bottom Mini Status Strip (1..9 quick glance, also clickable to open detail)
            Button {
                selectedWing = side
            } label: {
                HStack(spacing: 6) {
                    ForEach(blinds) { b in
                        let d = b.day?.position ?? 100
                        let n = b.night?.position ?? 100
                        let moving = (b.day?.isMoving == true) || (b.night?.isMoving == true)
                        let stripColor: Color = {
                            if moving { return ConsoleTheme.silver }
                            if d <= 10 && n <= 10 { return ConsoleTheme.neonGreen }
                            if d >= 90 && n <= 10 { return ConsoleTheme.neonPurple }
                            if d >= 90 && n >= 90 { return ConsoleTheme.g300 }
                            return ConsoleTheme.silver
                        }()
                        VStack(spacing: 3) {
                            Rectangle()
                                .fill(stripColor)
                                .frame(height: 4)
                            Text("\(b.index)")
                                .font(ConsoleTheme.data(10, weight: .bold))
                                .foregroundStyle(ConsoleTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .glassCard(cornerRadius: ConsoleTheme.radiusSubtle, fill: ConsoleTheme.black, border: ConsoleTheme.divider)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
    }

    private func averagePosition(for list: [HABlindPair], layer: HABlindLayer) -> Int {
        let vals = list.compactMap { layer == .day ? $0.day?.position : $0.night?.position }
        guard !vals.isEmpty else { return 100 }
        return vals.reduce(0, +) / vals.count
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(ConsoleTheme.data(11, weight: .bold))
            .tracking(1.4)
            .foregroundStyle(ConsoleTheme.textSecondary)
    }

    private func compactActionButton(_ title: String, icon: String, accent: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                Text(title)
                    .font(ConsoleTheme.label(12, weight: .bold))
            }
            .foregroundStyle(ConsoleTheme.white)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: accent.opacity(0.6))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Single Blind Unit Card (Day + Night Dual Sliders & Controls)

private struct BlindUnitCard: View {
    @EnvironmentObject private var store: ConsoleStore
    let blind: HABlindPair

    @State private var dayDraft: Double = 100
    @State private var nightDraft: Double = 100
    @State private var draggingDay = false
    @State private var draggingNight = false

    private var summaryBadge: (text: String, variant: UMXTag.Variant) {
        if (blind.day?.isMoving == true) || (blind.night?.isMoving == true) {
            return ("运行中", .default)
        }
        let d = blind.day?.position ?? 100
        let n = blind.night?.position ?? 100
        if d <= 10 && n <= 10 { return ("柔光", .accent) }
        if d >= 90 && n <= 10 { return ("全遮光", .purple) }
        if d >= 90 && n >= 90 { return ("全通透", .outline) }
        return ("自定义", .default)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text(blind.codeTag)
                    .font(ConsoleTheme.data(11, weight: .bold))
                    .foregroundStyle(ConsoleTheme.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: ConsoleTheme.radiusSubtle, style: .continuous)
                            .fill(blind.side == .left ? ConsoleTheme.neonGreen : ConsoleTheme.silver)
                    )

                Text(blind.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(ConsoleTheme.white)

                Spacer()

                let badge = summaryBadge
                UMXTag(text: badge.text, variant: badge.variant)
            }

            if let day = blind.day {
                motorControlRow(
                    label: "日帘",
                    accent: ConsoleTheme.neonGreen,
                    motor: day,
                    draft: $dayDraft,
                    isDragging: $draggingDay
                )
            }

            if let night = blind.night {
                Rectangle().fill(ConsoleTheme.divider).frame(height: 1)
                motorControlRow(
                    label: "夜帘",
                    accent: ConsoleTheme.neonPurple,
                    motor: night,
                    draft: $nightDraft,
                    isDragging: $draggingNight
                )
            }
        }
        .padding(16)
        .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
        .onAppear {
            dayDraft = Double(blind.day?.position ?? 100)
            nightDraft = Double(blind.night?.position ?? 100)
        }
        .onChange(of: blind.day?.position) { _, newPos in
            if !draggingDay, let p = newPos {
                dayDraft = Double(p)
            }
        }
        .onChange(of: blind.night?.position) { _, newPos in
            if !draggingNight, let p = newPos {
                nightDraft = Double(p)
            }
        }
    }

    private func motorControlRow(
        label: String,
        accent: Color,
        motor: HABlindMotor,
        draft: Binding<Double>,
        isDragging: Binding<Bool>
    ) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Rectangle()
                        .fill(accent)
                        .frame(width: 4, height: 12)
                    Text(label)
                        .font(ConsoleTheme.label(12, weight: .bold))
                        .foregroundStyle(ConsoleTheme.white)
                }

                Text(motor.isUnavailable ? "离线" : "\(Int(draft.wrappedValue))%")
                    .font(ConsoleTheme.data(12, weight: .bold))
                    .foregroundStyle(motor.isUnavailable ? ConsoleTheme.error : accent)
                    .frame(width: 44, alignment: .leading)

                Spacer()

                miniMotorButton("chevron.up") {
                    draft.wrappedValue = 100
                    store.controlSingleBlind(entityId: motor.entityId, action: .open, label: "\(blind.title) \(label)")
                }
                miniMotorButton("stop.fill") {
                    store.controlSingleBlind(entityId: motor.entityId, action: .stop, label: "\(blind.title) \(label)")
                }
                miniMotorButton("chevron.down") {
                    draft.wrappedValue = 0
                    store.controlSingleBlind(entityId: motor.entityId, action: .close, label: "\(blind.title) \(label)")
                }
            }

            UMXSlider(
                value: draft,
                range: 0...100,
                step: 5,
                fillColor: accent,
                onEditingChanged: { editing in
                    isDragging.wrappedValue = editing
                },
                onEditingEnded: {
                    store.setSingleBlindPosition(
                        entityId: motor.entityId,
                        position: Int(draft.wrappedValue.rounded()),
                        label: "\(blind.title) \(label)"
                    )
                }
            )
            .opacity(motor.isUnavailable ? 0.35 : 1.0)
            .disabled(motor.isUnavailable)
        }
    }

    private func miniMotorButton(_ systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(ConsoleTheme.white)
                .frame(width: 34, height: 28)
                .glassCard(cornerRadius: ConsoleTheme.radiusSubtle, fill: ConsoleTheme.black, border: ConsoleTheme.g300)
        }
        .buttonStyle(.plain)
    }
}
