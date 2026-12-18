import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: ConsoleStore
    @State private var hostInput: String = ""
    @State private var portInput: String = "8338"
    @State private var nameInput: String = ""
    @State private var useHTTPS: Bool = false

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 16) {
                // LAN Auto-Discovery Card
                LANDiscoveryCard(discovery: store.discovery) { srv in
                    store.connectToDiscovered(srv)
                    syncFromProfile()
                }

                // PVE Unified Gateway Card
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("PVE 统一网关（Companion + 调色桥）")
                            .font(ConsoleTheme.label(14, weight: .bold))
                            .tracking(1.2)
                            .foregroundStyle(ConsoleTheme.white)
                        Spacer()
                        UMXTag(
                            text: store.gatewayOnline ? "在线" : "离线",
                            variant: store.gatewayOnline ? .accent : .outline
                        )
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("GATEWAY URL // 网关地址")
                            .font(ConsoleTheme.data(10, weight: .bold))
                            .foregroundStyle(ConsoleTheme.textMuted)
                        TextField("http://gateway.local:8090", text: $store.gatewayURLString)
                            .keyboardType(.URL)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .umxInputStyle()
                    }

                    HStack(spacing: 8) {
                        Circle()
                            .fill(store.gatewayOnline ? ConsoleTheme.neonGreen : ConsoleTheme.textMuted)
                            .frame(width: 8, height: 8)
                        Text(store.gatewayOnline ? "在线 · 老虎控台/灯膜/大屏 实时同步" : "离线 · 已自动回退到主控机直连")
                            .font(ConsoleTheme.data(12, weight: .bold))
                            .foregroundStyle(store.gatewayOnline ? ConsoleTheme.neonGreen : ConsoleTheme.textSecondary)
                    }

                    HStack(spacing: 8) {
                        Circle()
                            .fill(store.useGatewayTitan ? ConsoleTheme.neonGreen : ConsoleTheme.textMuted)
                            .frame(width: 8, height: 8)
                        Text(store.useGatewayTitan ? "老虎控台写入：正常（网关直控）" : "老虎控台写入：异常 · 灯光开关/雾机/控台调色已回退主控机 MIDI")
                            .font(ConsoleTheme.data(12, weight: .bold))
                            .foregroundStyle(store.useGatewayTitan ? ConsoleTheme.neonGreen : ConsoleTheme.textSecondary)
                    }

                    HStack(spacing: 8) {
                        Circle()
                            .fill(store.isGatewayAIReady ? ConsoleTheme.neonPurple : ConsoleTheme.textMuted)
                            .frame(width: 8, height: 8)
                        Text(store.isGatewayAIReady
                             ? "AI 总控引擎 (PVE LiteLLM)：已就绪 · \(store.selectedAIModel)"
                             : "AI 总控引擎 (PVE LiteLLM)：未连接")
                            .font(ConsoleTheme.data(12, weight: .bold))
                            .foregroundStyle(store.isGatewayAIReady ? ConsoleTheme.white : ConsoleTheme.textSecondary)
                    }

                    Text("调色、灯光开关、雾机与一键全关优先走网关；窗帘仍走 Home Assistant。")
                        .font(.system(size: 12))
                        .foregroundStyle(ConsoleTheme.textMuted)
                }
                .padding(20)
                .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)

                // Server Connection Card
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("SERVER CONNECTION // 主控服务器连接")
                            .font(ConsoleTheme.label(14, weight: .bold))
                            .tracking(1.4)
                            .foregroundStyle(ConsoleTheme.white)
                        Spacer()
                        UMXTag(
                            text: store.connectionStatus.label,
                            variant: store.connectionStatus == .connected ? .accent : .outline
                        )
                    }

                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("LABEL // 备注名称")
                                .font(ConsoleTheme.data(10, weight: .bold))
                                .foregroundStyle(ConsoleTheme.textMuted)
                            TextField("展厅主控机", text: $nameInput)
                                .umxInputStyle()
                        }
                        .frame(width: 180)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("HOST // 服务器 IP")
                                .font(ConsoleTheme.data(10, weight: .bold))
                                .foregroundStyle(ConsoleTheme.textMuted)
                            TextField("console.local", text: $hostInput)
                                .keyboardType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .umxInputStyle()
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("PORT // 端口")
                                .font(ConsoleTheme.data(10, weight: .bold))
                                .foregroundStyle(ConsoleTheme.textMuted)
                            TextField("8338", text: $portInput)
                                .keyboardType(.numberPad)
                                .umxInputStyle()
                        }
                        .frame(width: 110)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("HTTPS")
                                .font(ConsoleTheme.data(10, weight: .bold))
                                .foregroundStyle(ConsoleTheme.textMuted)
                            Toggle("", isOn: $useHTTPS)
                                .labelsHidden()
                                .tint(ConsoleTheme.neonGreen)
                                .padding(.top, 8)
                        }
                    }

                    HStack(spacing: 12) {
                        Button("SAVE & CONNECT") {
                            applyAndConnect()
                        }
                        .buttonStyle(UMXButtonStyle(variant: .accent))

                        Button("SAVE PRESET") {
                            applyProfileOnly()
                            store.saveCurrentProfileToPresets()
                        }
                        .buttonStyle(UMXButtonStyle(variant: .secondary))

                        Button("DEMO MODE") {
                            store.enterDemoMode()
                        }
                        .buttonStyle(UMXButtonStyle(variant: .ghost))

                        Spacer()

                        if store.connectionStatus == .connected {
                            Button("DISCONNECT") {
                                store.disconnect()
                            }
                            .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
                        }
                    }

                    if !store.savedProfiles.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("SAVED PROFILES // 常用服务器")
                                .font(ConsoleTheme.data(10, weight: .bold))
                                .foregroundStyle(ConsoleTheme.textMuted)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(store.savedProfiles) { preset in
                                        Button {
                                            store.selectPreset(preset)
                                            syncFromProfile()
                                        } label: {
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(preset.name)
                                                    .font(.system(size: 13, weight: .bold))
                                                    .foregroundStyle(ConsoleTheme.white)
                                                Text("\(preset.useHTTPS ? "https" : "http")://\(preset.host):\(String(preset.port))")
                                                    .font(ConsoleTheme.data(11))
                                                    .foregroundStyle(ConsoleTheme.textSecondary)
                                            }
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                            .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: ConsoleTheme.g300)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(20)
                .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)

                // Home Assistant Smart Curtains Card
                HomeAssistantSettingsCard(ha: store.ha)

                // Hardware Telemetry
                if let devices = store.state?.devices {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("HARDWARE TELEMETRY // 现场硬件连接")
                            .font(ConsoleTheme.label(14, weight: .bold))
                            .tracking(1.4)
                            .foregroundStyle(ConsoleTheme.white)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                            deviceCard(
                                title: "MADRIX 像素矩阵",
                                online: devices.madrix?.connected == true,
                                detail: devices.madrix?.connected == true
                                    ? "S\(devices.madrix?.storage?.value ?? "-") · P\(devices.madrix?.place?.value ?? "-") · MASTER \(Int(devices.madrix?.master ?? 0))"
                                    : (devices.madrix?.lastError?.isEmpty == false ? devices.madrix!.lastError! : "OFFLINE"),
                                primaryActionTitle: devices.madrix?.connected == true ? "REFRESH" : "CONNECT"
                            ) {
                                store.deviceAction(devices.madrix?.connected == true ? "deviceRefresh" : "deviceConnect", which: "madrix")
                            }

                            deviceCard(
                                title: "RESOLUME ARENA",
                                online: devices.arena?.connected == true,
                                detail: devices.arena?.connected == true
                                    ? "WS ONLINE · MASTER \(Int(devices.arena?.master ?? 0))"
                                    : (devices.arena?.lastError?.isEmpty == false ? devices.arena!.lastError! : "OFFLINE"),
                                primaryActionTitle: devices.arena?.connected == true ? "REFRESH" : "CONNECT"
                            ) {
                                store.deviceAction(devices.arena?.connected == true ? "deviceRefresh" : "deviceConnect", which: "arena")
                            }

                            deviceCard(
                                title: "MIDI BRIDGE",
                                online: devices.midi?.desktopConnected == true,
                                detail: "TRANSPORT: \((devices.midi?.transport ?? "WINMM").uppercased())",
                                primaryActionTitle: "RESCAN"
                            ) {
                                store.deviceAction("midiRefresh", which: "midi")
                            }

                            deviceCard(
                                title: "RS485 SERIAL",
                                online: devices.serial?.isOpen == true,
                                detail: devices.serial?.portName.map { "PORT: \($0)" } ?? (devices.serial?.isOpen == true ? "LISTENING" : "NO PORT OPEN"),
                                primaryActionTitle: "REFRESH"
                            ) {
                                store.deviceAction("serialRefresh", which: "serial")
                            }
                        }
                    }
                    .padding(20)
                    .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
                }
            }
            .padding(20)
        }
        .onAppear(perform: syncFromProfile)
    }

    private func syncFromProfile() {
        nameInput = store.profile.name
        hostInput = store.profile.host
        portInput = String(store.profile.port)
        useHTTPS = store.profile.useHTTPS
    }

    private func applyProfileOnly() {
        let host = hostInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let port = Int(portInput.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 8338
        let name = nameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        store.profile = ServerProfile(
            id: store.profile.id,
            name: name.isEmpty ? host : name,
            host: host.isEmpty ? "127.0.0.1" : host,
            port: port,
            useHTTPS: useHTTPS
        )
    }

    private func applyAndConnect() {
        applyProfileOnly()
        store.connect()
    }

    private func deviceCard(
        title: String,
        online: Bool,
        detail: String,
        primaryActionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Rectangle()
                        .fill(online ? ConsoleTheme.neonGreen : ConsoleTheme.g500)
                        .frame(width: 8, height: 8)
                    Text(title)
                        .font(ConsoleTheme.label(13, weight: .bold))
                        .foregroundStyle(ConsoleTheme.white)
                }
                Text(detail)
                    .font(ConsoleTheme.data(11))
                    .foregroundStyle(ConsoleTheme.textSecondary)
                    .lineLimit(2)
            }
            Spacer()
            Button(primaryActionTitle, action: action)
                .buttonStyle(UMXButtonStyle(variant: .secondary, compact: true))
        }
        .padding(14)
        .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: online ? ConsoleTheme.g300 : ConsoleTheme.divider)
    }
}

private struct LANDiscoveryCard: View {
    @EnvironmentObject private var store: ConsoleStore
    @ObservedObject var discovery: LANDiscoveryService
    let onSelect: (DiscoveredServer) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("LAN AUTO-SCAN // 局域网自动扫描")
                    .font(ConsoleTheme.label(14, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(ConsoleTheme.white)

                if !discovery.detectedSubnet.isEmpty {
                    UMXTag(text: discovery.detectedSubnet, variant: .outline)
                }

                Spacer()

                Button(discovery.isScanning ? "STOP SCAN" : "SCAN LAN") {
                    if discovery.isScanning {
                        discovery.stopScan()
                    } else {
                        store.scanLAN(autoConnect: false)
                    }
                }
                .buttonStyle(UMXButtonStyle(variant: discovery.isScanning ? .danger : .accent, compact: true))
            }

            if discovery.isScanning {
                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(ConsoleTheme.divider).frame(height: 4)
                            Rectangle()
                                .fill(ConsoleTheme.neonGreen)
                                .frame(width: geo.size.width * discovery.progress, height: 4)
                        }
                    }
                    .frame(height: 4)
                    Text("\(discovery.statusText) (\(Int(discovery.progress * 100))%)")
                        .font(ConsoleTheme.data(11))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                }
            } else {
                Text(discovery.statusText)
                    .font(ConsoleTheme.data(12))
                    .foregroundStyle(ConsoleTheme.textSecondary)
            }

            if !discovery.discovered.isEmpty {
                VStack(spacing: 10) {
                    ForEach(discovery.discovered) { srv in
                        let isCurrent = store.profile.host == srv.host && store.profile.port == srv.port && store.connectionStatus == .connected
                        HStack(spacing: 12) {
                            Rectangle()
                                .fill(ConsoleTheme.neonGreen)
                                .frame(width: 4, height: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 8) {
                                    Text("\(srv.host):\(String(srv.port))")
                                        .font(ConsoleTheme.data(15, weight: .bold))
                                        .foregroundStyle(ConsoleTheme.white)
                                    UMXTag(text: "\(srv.latencyMs)MS", variant: .outline)
                                }
                                Text(srv.summary)
                                    .font(.system(size: 13))
                                    .foregroundStyle(ConsoleTheme.textSecondary)
                            }
                            Spacer()
                            Button(isCurrent ? "CONNECTED" : "CONNECT") {
                                onSelect(srv)
                            }
                            .buttonStyle(UMXButtonStyle(variant: isCurrent ? .secondary : .accent, compact: true))
                        }
                        .padding(14)
                        .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: isCurrent ? ConsoleTheme.neonGreen : ConsoleTheme.g300)
                    }
                }
            }
        }
        .padding(20)
        .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
    }
}

private struct HomeAssistantSettingsCard: View {
    @EnvironmentObject private var store: ConsoleStore
    @ObservedObject var ha: HomeAssistantService
    @State private var nameInput: String = ""
    @State private var urlInput: String = ""
    @State private var tokenInput: String = ""
    @State private var selectedDiscoveredForConfig: DiscoveredHomeAssistant? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("HOME ASSISTANT // 智能窗帘中控")
                    .font(ConsoleTheme.label(14, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(ConsoleTheme.white)

                if !ha.scanSubnet.isEmpty {
                    UMXTag(text: ha.scanSubnet, variant: .outline)
                }

                Spacer()

                UMXTag(
                    text: ha.status.isOnline ? "\(ha.status.label) · \(ha.blinds.count) 扇" : ha.status.label,
                    variant: ha.status.isOnline ? .accent : .outline
                )

                Button(ha.isScanning ? "STOP SCAN" : "SCAN LAN HA") {
                    if ha.isScanning {
                        ha.stopScan()
                    } else {
                        ha.scanLAN(promptIfFound: true, ignoreExclusions: true)
                    }
                }
                .buttonStyle(UMXButtonStyle(variant: ha.isScanning ? .danger : .accent, compact: true))
            }

            // LAN HA Discovery Progress & Found Hosts
            if ha.isScanning {
                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(ConsoleTheme.divider).frame(height: 4)
                            Rectangle()
                                .fill(ConsoleTheme.neonGreen)
                                .frame(width: geo.size.width * ha.scanProgress, height: 4)
                        }
                    }
                    .frame(height: 4)
                    Text("\(ha.scanStatusText) (\(Int(ha.scanProgress * 100))%)")
                        .font(ConsoleTheme.data(11))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                }
            } else if !ha.discoveredHosts.isEmpty {
                VStack(spacing: 8) {
                    ForEach(ha.discoveredHosts) { item in
                        let isCurrent = ha.normalizedBaseURL == item.baseURL && ha.status.isOnline
                        HStack(spacing: 12) {
                            Rectangle()
                                .fill(isCurrent ? ConsoleTheme.neonGreen : ConsoleTheme.silver)
                                .frame(width: 4, height: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 8) {
                                    Text(item.baseURL)
                                        .font(ConsoleTheme.data(15, weight: .bold))
                                        .foregroundStyle(ConsoleTheme.white)
                                    UMXTag(text: "\(item.latencyMs)MS", variant: .outline)
                                }
                                Text("\(item.providerName) · 端口 \(item.port)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(ConsoleTheme.textSecondary)
                            }
                            Spacer()
                            Button(isCurrent ? "配置 / 换令牌" : "添加并配置") {
                                selectedDiscoveredForConfig = item
                            }
                            .buttonStyle(UMXButtonStyle(variant: isCurrent ? .secondary : .accent, compact: true))
                        }
                        .padding(12)
                        .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: isCurrent ? ConsoleTheme.neonGreen : ConsoleTheme.g300)
                    }
                }
            }

            Rectangle().fill(ConsoleTheme.divider).frame(height: 1)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("NAME // 备注名称")
                        .font(ConsoleTheme.data(10, weight: .bold))
                        .foregroundStyle(ConsoleTheme.textMuted)
                    TextField("展厅 Home Assistant", text: $nameInput)
                        .umxInputStyle()
                }
                .frame(width: 180)

                VStack(alignment: .leading, spacing: 6) {
                    Text("URL // HA 地址")
                        .font(ConsoleTheme.data(10, weight: .bold))
                        .foregroundStyle(ConsoleTheme.textMuted)
                    TextField("http://homeassistant.local:8123", text: $urlInput)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .umxInputStyle()
                }
                .frame(width: 220)

                VStack(alignment: .leading, spacing: 6) {
                    Text("TOKEN // 长期访问令牌")
                        .font(ConsoleTheme.data(10, weight: .bold))
                        .foregroundStyle(ConsoleTheme.textMuted)
                    SecureField("粘贴 Home Assistant 长期访问令牌", text: $tokenInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .umxInputStyle()
                }
            }

            HStack(spacing: 12) {
                Button("SAVE & CONNECT HA") {
                    Task {
                        do {
                            let count = try await ha.verifyAndSave(name: nameInput, rawURL: urlInput, rawToken: tokenInput)
                            store.showToast("已连接 \(ha.serverName)（同步 \(count) 扇窗帘）")
                        } catch {
                            store.showToast(error.localizedDescription, isError: true)
                        }
                    }
                }
                .buttonStyle(UMXButtonStyle(variant: .accent))

                Button("REFRESH BLINDS") {
                    ha.refresh()
                    store.showToast("正在刷新窗帘实时状态")
                }
                .buttonStyle(UMXButtonStyle(variant: .secondary))

                Spacer()

                if !ha.baseURL.isEmpty || !ha.token.isEmpty {
                    Button("移除并重新发现") {
                        ha.clearConfiguration()
                        nameInput = ha.serverName
                        urlInput = ""
                        tokenInput = ""
                        ha.scanLAN(promptIfFound: true, ignoreExclusions: true)
                        store.showToast("已清除 HA 配置，正在重新扫描局域网...")
                    }
                    .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
                }
            }
        }
        .padding(20)
        .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
        .onAppear {
            syncFields()
        }
        .onChange(of: ha.baseURL) { _, _ in syncFields() }
        .onChange(of: ha.token) { _, _ in syncFields() }
        .sheet(item: $selectedDiscoveredForConfig) { found in
            HomeAssistantDiscoverySheet(ha: ha, discovered: found, startDirectlyInForm: true)
                .environmentObject(store)
        }
    }

    private func syncFields() {
        nameInput = ha.serverName
        urlInput = ha.baseURL
        tokenInput = ha.token
    }
}
