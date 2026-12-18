import SwiftUI

struct MainConsoleView: View {
    @EnvironmentObject private var store: ConsoleStore
    @State private var showLoginSheet = false
    @State private var showAllOffConfirm = false

    var body: some View {
        ZStack {
            ConsoleTheme.black.ignoresSafeArea()

            HStack(spacing: 0) {
                sidebarView
                    .frame(width: 248)
                    .background(ConsoleTheme.g100)
                    .overlay(alignment: .trailing) {
                        Rectangle()
                            .fill(ConsoleTheme.divider)
                            .frame(width: 1)
                    }

                VStack(spacing: 0) {
                    topBarView
                        .frame(height: 68)
                        .background(ConsoleTheme.g100)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(ConsoleTheme.divider)
                                .frame(height: 1)
                        }

                    contentStage
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(ConsoleTheme.black)
                        .clipped()
                }
            }

            if store.isScreenLocked {
                screenLockOverlay
                    .transition(.opacity)
            }

            if let toast = store.toast {
                VStack {
                    Spacer()
                    HStack(spacing: 10) {
                        Rectangle()
                            .fill(toast.isError ? ConsoleTheme.error : ConsoleTheme.neonGreen)
                            .frame(width: 4, height: 18)
                        Text(toast.message)
                            .font(ConsoleTheme.data(13, weight: .bold))
                            .foregroundStyle(ConsoleTheme.white)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .glassCard(
                        cornerRadius: ConsoleTheme.radiusControl,
                        fill: ConsoleTheme.g100,
                        border: toast.isError ? ConsoleTheme.error : ConsoleTheme.neonGreen
                    )
                    .padding(.bottom, 24)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(90)
            }
        }
        .onChange(of: store.connectionStatus) { _, status in
            if status == .needsLogin {
                showLoginSheet = true
            }
        }
        .sheet(isPresented: $showLoginSheet) {
            LoginSheetView()
                .environmentObject(store)
        }
        .sheet(item: Binding(
            get: { store.ha.pendingDiscoveredPrompt },
            set: { store.ha.pendingDiscoveredPrompt = $0 }
        )) { discoveredHA in
            HomeAssistantDiscoverySheet(ha: store.ha, discovered: discoveredHA)
                .environmentObject(store)
        }
        .confirmationDialog(
            "确认关闭展厅全部设备？",
            isPresented: $showAllOffConfirm,
            titleVisibility: .visible
        ) {
            Button("确认一键全关", role: .destructive) {
                store.allOffEverything()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将立即停止时序与开场秀，并关闭灯光回路（含雾机）、灯膜天幕、大屏影像。请确认当前展厅无需照明与演示。")
        }
    }

    // MARK: - Sidebar (Grouped Strictly by Physical Exhibition Hardware)

    private var sidebarView: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Official UMX Brand Header
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Image("UMXSymbolXSolid")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 24, height: 24)
                        .foregroundStyle(ConsoleTheme.white)

                    Image("UMXWordmark")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(height: 18)
                        .foregroundStyle(ConsoleTheme.white)

                    Spacer()
                }

                Text("A WAY OF FUTURE LIVING · LIGHT CONSOLE")
                    .font(ConsoleTheme.data(9, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(ConsoleTheme.textMuted)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            .overlay(alignment: .bottom) {
                Rectangle().fill(ConsoleTheme.divider).frame(height: 1)
            }

            // Server & Gateway Telemetry Link
            Button {
                store.destination = .engineering
            } label: {
                HStack(spacing: 10) {
                    Rectangle()
                        .fill(store.gatewayOnline ? ConsoleTheme.neonGreen : store.connectionStatus.dotColor)
                        .frame(width: 6, height: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.gatewayOnline ? "UNIFIED GATEWAY // 在线" : store.connectionStatus.label.uppercased())
                            .font(ConsoleTheme.data(10, weight: .bold))
                            .tracking(0.6)
                            .foregroundStyle(ConsoleTheme.white)
                            .lineLimit(1)
                        Text(store.connectionStatus == .demo ? "DEMO // LOCAL" : (store.gatewayOnline ? "PVE 网关 · 主控 \(store.profile.host)" : "\(store.profile.host):\(String(store.profile.port))"))
                            .font(ConsoleTheme.data(10))
                            .foregroundStyle(ConsoleTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(ConsoleTheme.textMuted)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: store.gatewayOnline ? ConsoleTheme.g300 : ConsoleTheme.divider)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            // Hardware Device Navigation
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("EXHIBITION HARDWARE // 展厅设备")
                        .font(ConsoleTheme.data(10, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(ConsoleTheme.textMuted)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 3)

                    ForEach(HardwareDevice.allCases) { dev in
                        let active = store.activeCount(for: dev)
                        sidebarButton(
                            code: dev.codeTag,
                            title: dev.title,
                            icon: dev.icon,
                            badge: active > 0 ? "\(active)" : nil,
                            isSelected: store.destination == .device(dev),
                            isPurple: dev.isPurpleAccent
                        ) {
                            store.destination = .device(dev)
                        }
                    }

                    Rectangle()
                        .fill(ConsoleTheme.divider)
                        .frame(height: 1)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 6)

                    Text("SMART & ENGINEERING // 智能与工程")
                        .font(ConsoleTheme.data(10, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(ConsoleTheme.textMuted)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 3)

                    sidebarButton(
                        code: "AI-07",
                        title: "AI 语音控制",
                        icon: "waveform.and.mic",
                        badge: store.isAISending
                            ? "AI"
                            : (store.activeEnabledScheduleCount > 0
                                ? "\(store.activeEnabledScheduleCount)"
                                : (store.state?.seq?.isRunning == true ? "RUN" : nil)),
                        isSelected: store.destination == .ai,
                        isPurple: true
                    ) {
                        store.destination = .ai
                    }

                    sidebarButton(
                        code: "ENG-08",
                        title: "工程调试与连接",
                        icon: "wrench.and.screwdriver.fill",
                        badge: nil,
                        isSelected: store.destination == .engineering,
                        isPurple: false
                    ) {
                        store.destination = .engineering
                    }
                }
                .padding(.horizontal, 12)
            }

            Spacer()

            // Anti-Accidental-Touch Lock Trigger
            VStack(spacing: 0) {
                Rectangle().fill(ConsoleTheme.divider).frame(height: 1)
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        store.isScreenLocked = true
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 13, weight: .bold))
                        Text("LOCK · 防误触锁屏")
                            .font(ConsoleTheme.label(12, weight: .bold))
                            .tracking(1.0)
                            .lineLimit(1)
                        Spacer()
                    }
                    .foregroundStyle(ConsoleTheme.white)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: ConsoleTheme.g300)
                }
                .buttonStyle(.plain)
                .padding(14)
            }
        }
    }

    private func sidebarButton(
        code: String,
        title: String,
        icon: String,
        badge: String?,
        isSelected: Bool,
        isPurple: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let activeBg = isPurple ? ConsoleTheme.neonPurple : ConsoleTheme.neonGreen
        let activeFg = isPurple ? ConsoleTheme.white : ConsoleTheme.black

        return Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(isSelected ? activeFg : ConsoleTheme.textSecondary)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(isSelected ? activeFg : ConsoleTheme.white)
                    Text(code)
                        .font(ConsoleTheme.data(9, weight: .bold))
                        .foregroundStyle(isSelected ? activeFg.opacity(0.75) : ConsoleTheme.textMuted)
                }

                Spacer()

                if let badge {
                    Text(badge)
                        .font(ConsoleTheme.data(10, weight: .bold))
                        .foregroundStyle(isSelected ? activeBg : (isPurple ? ConsoleTheme.white : ConsoleTheme.black))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: ConsoleTheme.radiusSubtle, style: .continuous)
                                .fill(isSelected ? activeFg : (isPurple ? ConsoleTheme.neonPurple : ConsoleTheme.neonGreen))
                        )
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 46)
            .background(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                    .fill(isSelected ? activeBg : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                    .stroke(isSelected ? Color.clear : ConsoleTheme.divider.opacity(0.55), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Top Telemetry & Quick Hall Action Bar

    private var topBarView: some View {
        HStack(spacing: 14) {
            Text(store.destination.title.uppercased())
                .font(ConsoleTheme.heading(18, weight: .bold))
                .tracking(1.4)
                .foregroundStyle(ConsoleTheme.white)

            if store.isOpeningShowPlaying {
                let pos = Int(max(0, store.openingShowPosition))
                HStack(spacing: 10) {
                    Rectangle()
                        .fill(ConsoleTheme.neonGreen)
                        .frame(width: 6, height: 6)
                    Text(String(format: "SHOW LIVE · %02d:%02d", pos / 60, pos % 60))
                        .font(ConsoleTheme.data(11, weight: .bold))
                        .foregroundStyle(ConsoleTheme.neonGreen)
                        .lineLimit(1)
                    Button("停止开场秀") {
                        store.stopOpeningShow()
                    }
                    .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
                }
                .padding(.leading, 12)
                .padding(.trailing, 4)
                .padding(.vertical, 4)
                .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: ConsoleTheme.neonGreen)
            } else if let nextTimer = store.nextCountdownSchedule {
                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    let remain = max(0, Int((nextTimer.nextRunMs / 1000.0) - context.date.timeIntervalSince1970))
                    HStack(spacing: 10) {
                        Rectangle()
                            .fill(ConsoleTheme.neonPurple)
                            .frame(width: 6, height: 6)
                        Text(String(format: "TIMER · %02d:%02d · %@", remain / 60, remain % 60, nextTimer.title))
                            .font(ConsoleTheme.data(11, weight: .bold))
                            .foregroundStyle(ConsoleTheme.white)
                            .lineLimit(1)
                        Button("取消") {
                            store.cancelSchedule(id: nextTimer.id)
                        }
                        .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
                    }
                    .padding(.leading, 12)
                    .padding(.trailing, 4)
                    .padding(.vertical, 4)
                    .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: ConsoleTheme.neonPurple)
                }
            } else if let seq = store.state?.seq, seq.isRunning {
                HStack(spacing: 10) {
                    Rectangle()
                        .fill(ConsoleTheme.neonGreen)
                        .frame(width: 6, height: 6)
                    Text(seq.scene?.isEmpty == false ? "SEQ // \(seq.scene!)" : (seq.desc ?? "SEQUENCE RUNNING"))
                        .font(ConsoleTheme.data(11, weight: .bold))
                        .foregroundStyle(ConsoleTheme.neonGreen)
                        .lineLimit(1)
                    Button("STOP") {
                        store.stopSequence()
                    }
                    .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
                }
                .padding(.leading, 12)
                .padding(.trailing, 4)
                .padding(.vertical, 4)
                .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: ConsoleTheme.neonGreen)
            }

            Spacer()

            // Live Hardware Status Indicators (Gateway-backed, zero dead RS485 chips)
            HStack(spacing: 6) {
                deviceStatusChip("网关", online: store.gatewayOnline)
                deviceStatusChip(
                    "控台",
                    online: store.gatewayOnline
                        ? (store.gatewayState?.titan?.connected == true)
                        : (store.state?.devices?.midi?.desktopConnected == true)
                )
                deviceStatusChip(
                    "灯膜",
                    online: store.gatewayOnline
                        ? (store.gatewayState?.madrix?.connected == true)
                        : (store.state?.devices?.madrix?.connected == true)
                )
                deviceStatusChip(
                    "大屏",
                    online: store.gatewayOnline
                        ? (store.gatewayState?.arena?.connected == true)
                        : (store.state?.devices?.arena?.connected == true)
                )
                deviceStatusChip("窗帘", online: store.ha.status.isOnline)
            }

            // Always-accessible high-frequency safe hall actions
            if store.state != nil || store.gatewayOnline {
                Button {
                    store.applyWelcomeBrightScene()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sun.max.fill")
                        Text("迎宾全亮")
                    }
                }
                .buttonStyle(UMXButtonStyle(variant: .secondary, compact: true))

                Button {
                    showAllOffConfirm = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "power")
                        Text("一键全关")
                    }
                }
                .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
            }
        }
        .padding(.horizontal, 20)
    }

    private func deviceStatusChip(_ label: String, online: Bool) -> some View {
        HStack(spacing: 6) {
            Rectangle()
                .fill(online ? ConsoleTheme.neonGreen : ConsoleTheme.g500)
                .frame(width: 6, height: 6)
            Text(label)
                .font(ConsoleTheme.data(10, weight: .bold))
                .foregroundStyle(online ? ConsoleTheme.white : ConsoleTheme.textMuted)
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .glassCard(cornerRadius: ConsoleTheme.radiusSubtle, fill: ConsoleTheme.black, border: online ? ConsoleTheme.g300 : ConsoleTheme.divider)
    }

    // MARK: - Main Content Stage

    @ViewBuilder
    private var contentStage: some View {
        let canOpenWithoutLegacyConsole = store.destination == .engineering
            || store.destination == .device(.relay)
            || (store.destination == .ai && store.gatewayOnline)
        if store.state == nil && !canOpenWithoutLegacyConsole {
            WelcomeConnectView(discovery: store.discovery)
        } else {
            switch store.destination {
            case .device(let dev):
                HardwareDeviceView(device: dev)
            case .ai:
                AIAssistantView()
            case .engineering:
                EngineeringView()
            }
        }
    }

    // MARK: - UMX Anti-Accidental-Touch Lock Overlay

    private var screenLockOverlay: some View {
        ZStack {
            ConsoleTheme.black.opacity(0.92)
                .ignoresSafeArea()

            VStack(spacing: 28) {
                Image("UMXSymbolXWireframe")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 72, height: 72)
                    .foregroundStyle(ConsoleTheme.white)

                VStack(spacing: 8) {
                    Text("CONSOLE LOCKED")
                        .font(ConsoleTheme.heading(24, weight: .bold))
                        .tracking(3.0)
                        .foregroundStyle(ConsoleTheme.white)
                    Text("防误触模式已激活 · 长按下方确认条 1 秒解锁控制台")
                        .font(.system(size: 14))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                }

                Text("HOLD TO UNLOCK // 长按解锁")
                    .font(ConsoleTheme.label(13, weight: .bold))
                    .tracking(2.0)
                    .foregroundStyle(ConsoleTheme.black)
                    .padding(.horizontal, 36)
                    .frame(height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                            .fill(ConsoleTheme.neonGreen)
                    )
                    .onLongPressGesture(minimumDuration: 0.9) {
                        let generator = UINotificationFeedbackGenerator()
                        generator.notificationOccurred(.success)
                        withAnimation(.easeOut(duration: 0.18)) {
                            store.isScreenLocked = false
                        }
                    }
            }
            .padding(44)
            .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
        }
        .zIndex(80)
    }
}

// MARK: - UMX Welcome & LAN Auto-Scan Stage

private struct WelcomeConnectView: View {
    @EnvironmentObject private var store: ConsoleStore
    @ObservedObject private var discovery: LANDiscoveryService

    init(discovery: LANDiscoveryService) {
        self.discovery = discovery
    }

    var body: some View {
        VStack(spacing: 28) {
            Image("UMXSymbolXWireframe")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 68, height: 68)
                .foregroundStyle(ConsoleTheme.white)

            VStack(spacing: 8) {
                Text(discovery.isScanning ? "SCANNING LOCAL NETWORK" : "UMX LIGHT CONSOLE DISCOVERY")
                    .font(ConsoleTheme.heading(24, weight: .bold))
                    .tracking(2.4)
                    .foregroundStyle(ConsoleTheme.white)
                Text(discovery.statusText)
                    .font(ConsoleTheme.data(13))
                    .foregroundStyle(ConsoleTheme.textSecondary)
            }

            if discovery.isScanning {
                VStack(spacing: 8) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(ConsoleTheme.divider).frame(height: 4)
                            Rectangle()
                                .fill(ConsoleTheme.neonGreen)
                                .frame(width: geo.size.width * discovery.progress, height: 4)
                        }
                    }
                    .frame(width: 420, height: 4)

                    Text("\(Int(discovery.progress * 100))% // \(discovery.detectedSubnet)")
                        .font(ConsoleTheme.data(11, weight: .bold))
                        .foregroundStyle(ConsoleTheme.neonGreen)
                }
            }

            if !discovery.discovered.isEmpty {
                VStack(spacing: 10) {
                    ForEach(discovery.discovered) { srv in
                        Button {
                            store.connectToDiscovered(srv)
                        } label: {
                            HStack(spacing: 14) {
                                Rectangle()
                                    .fill(ConsoleTheme.neonGreen)
                                    .frame(width: 4, height: 34)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(srv.host):\(String(srv.port))")
                                        .font(ConsoleTheme.data(16, weight: .bold))
                                        .foregroundStyle(ConsoleTheme.white)
                                    Text(srv.summary)
                                        .font(.system(size: 13))
                                        .foregroundStyle(ConsoleTheme.textSecondary)
                                }
                                Spacer()
                                UMXTag(text: "\(srv.latencyMs)MS", variant: .outline)
                                UMXTag(text: "CONNECT", variant: .accent)
                            }
                            .padding(14)
                            .frame(maxWidth: 540)
                            .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.g300)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 12) {
                Button(discovery.isScanning ? "RESCAN LAN" : "SCAN LAN & CONNECT") {
                    store.scanLAN(autoConnect: true)
                }
                .buttonStyle(UMXButtonStyle(variant: .accent))

                Button("DEMO MODE") {
                    store.enterDemoMode()
                }
                .buttonStyle(UMXButtonStyle(variant: .secondary))

                Button("MANUAL IP") {
                    store.destination = .engineering
                }
                .buttonStyle(UMXButtonStyle(variant: .ghost))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - UMX Login Sheet

struct LoginSheetView: View {
    @EnvironmentObject private var store: ConsoleStore
    @Environment(\.dismiss) private var dismiss
    @State private var account: String = "admin"
    @State private var password: String = ""
    @State private var errorMsg: String = ""
    @State private var loading = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                Image("UMXSymbolXSolid")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 40, height: 40)
                    .foregroundStyle(ConsoleTheme.white)
                    .padding(.top, 16)

                Text("AUTHENTICATION REQUIRED")
                    .font(ConsoleTheme.heading(20, weight: .bold))
                    .tracking(2.0)
                    .foregroundStyle(ConsoleTheme.white)

                Text("主控电脑已开启密码保护，请输入管理员账号密码")
                    .font(.system(size: 14))
                    .foregroundStyle(ConsoleTheme.textSecondary)

                VStack(spacing: 12) {
                    TextField("ACCOUNT // 账号", text: $account)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .umxInputStyle()

                    SecureField("PASSWORD // 密码", text: $password)
                        .umxInputStyle()
                }
                .frame(maxWidth: 360)

                if !errorMsg.isEmpty {
                    Text(errorMsg)
                        .font(ConsoleTheme.data(12, weight: .bold))
                        .foregroundStyle(ConsoleTheme.error)
                }

                Button(loading ? "VERIFYING..." : "SIGN IN // 登录") {
                    Task {
                        loading = true
                        errorMsg = ""
                        do {
                            try await store.login(account: account, password: password)
                            dismiss()
                        } catch {
                            errorMsg = error.localizedDescription
                        }
                        loading = false
                    }
                }
                .buttonStyle(UMXButtonStyle(variant: .accent))
                .disabled(loading)

                Spacer()
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ConsoleTheme.black)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("CANCEL") { dismiss() }
                        .foregroundStyle(ConsoleTheme.textSecondary)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
