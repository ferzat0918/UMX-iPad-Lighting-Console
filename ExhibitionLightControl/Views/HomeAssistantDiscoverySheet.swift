import SwiftUI

struct HomeAssistantDiscoverySheet: View {
    @EnvironmentObject private var store: ConsoleStore
    @ObservedObject var ha: HomeAssistantService
    let discovered: DiscoveredHomeAssistant
    var startDirectlyInForm: Bool = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var step: Int = 0 // 0 = 询问是否添加, 1 = 填写信息与令牌
    @State private var nameInput: String = "展厅 Home Assistant"
    @State private var urlInput: String = ""
    @State private var tokenInput: String = ""
    @State private var errorMessage: String = ""
    @State private var isVerifying: Bool = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if step == 0 {
                    confirmPromptView
                } else {
                    tokenSetupFormView
                }
            }
            .padding(28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ConsoleTheme.black)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        ha.dismissPromptForSession(discovered)
                        dismiss()
                    }
                    .foregroundStyle(ConsoleTheme.textSecondary)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            step = startDirectlyInForm ? 1 : 0
            urlInput = discovered.baseURL
            if !ha.serverName.isEmpty {
                nameInput = ha.serverName
            }
            if HomeAssistantService.normalizeURL(ha.baseURL) == discovered.baseURL {
                tokenInput = ha.token
            }
        }
    }

    // MARK: - Step 0: Discovery Confirmation Prompt

    private var confirmPromptView: some View {
        VStack(spacing: 24) {
            Spacer()

            ZStack {
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusCard, style: .continuous)
                    .fill(ConsoleTheme.g100)
                    .frame(width: 72, height: 72)
                    .overlay(
                        RoundedRectangle(cornerRadius: ConsoleTheme.radiusCard, style: .continuous)
                            .stroke(ConsoleTheme.neonGreen, lineWidth: 1.5)
                    )
                Image(systemName: "house.and.flag.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(ConsoleTheme.neonGreen)
            }

            VStack(spacing: 8) {
                Text("DISCOVERED HOME ASSISTANT")
                    .font(ConsoleTheme.heading(22, weight: .bold))
                    .tracking(2.0)
                    .foregroundStyle(ConsoleTheme.white)

                Text("在当前局域网自动发现一台 Home Assistant 智能中控，是否将其添加到展厅控台？")
                    .font(.system(size: 15))
                    .foregroundStyle(ConsoleTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            // Discovered Host Telemetry Card
            HStack(spacing: 14) {
                Rectangle()
                    .fill(ConsoleTheme.neonGreen)
                    .frame(width: 4, height: 40)

                VStack(alignment: .leading, spacing: 4) {
                    Text(discovered.baseURL)
                        .font(ConsoleTheme.data(18, weight: .bold))
                        .foregroundStyle(ConsoleTheme.white)
                    Text("\(discovered.providerName) · 端口 \(discovered.port)")
                        .font(ConsoleTheme.data(12))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                }

                Spacer()

                UMXTag(text: "\(discovered.latencyMs)MS", variant: .accent)
            }
            .padding(16)
            .frame(maxWidth: 460)
            .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.g300)

            VStack(spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        step = 1
                    }
                } label: {
                    Text("是的，添加并配置令牌")
                        .frame(maxWidth: 360)
                }
                .buttonStyle(UMXButtonStyle(variant: .accent))

                HStack(spacing: 12) {
                    Button {
                        ha.dismissPromptForSession(discovered)
                        dismiss()
                    } label: {
                        Text("暂不添加")
                            .frame(maxWidth: 170)
                    }
                    .buttonStyle(UMXButtonStyle(variant: .secondary, compact: true))

                    Button {
                        ha.ignoreDiscoveredHost(discovered)
                        dismiss()
                    } label: {
                        Text("不再提示此主机")
                            .frame(maxWidth: 170)
                    }
                    .buttonStyle(UMXButtonStyle(variant: .ghost, compact: true))
                }
            }

            Spacer()
        }
    }

    // MARK: - Step 1: Configuration & Token Input Form

    private var tokenSetupFormView: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("CONFIGURE HOME ASSISTANT")
                        .font(ConsoleTheme.heading(20, weight: .bold))
                        .tracking(1.6)
                        .foregroundStyle(ConsoleTheme.white)
                    Text("请确认地址并填入 Home Assistant 长期访问令牌（Long-Lived Access Token）")
                        .font(.system(size: 13))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                }
                Spacer()
                UMXTag(text: "\(discovered.latencyMs)MS", variant: .outline)
            }

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("NAME // 主机备注名称")
                        .font(ConsoleTheme.data(10, weight: .bold))
                        .foregroundStyle(ConsoleTheme.textMuted)
                    TextField("展厅 Home Assistant", text: $nameInput)
                        .umxInputStyle()
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("URL // HOME ASSISTANT 地址")
                        .font(ConsoleTheme.data(10, weight: .bold))
                        .foregroundStyle(ConsoleTheme.textMuted)
                    TextField("http://homeassistant.local:8123", text: $urlInput)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .umxInputStyle()
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("TOKEN // 长期访问令牌")
                            .font(ConsoleTheme.data(10, weight: .bold))
                            .foregroundStyle(ConsoleTheme.textMuted)
                        Spacer()
                        Button {
                            let clean = HomeAssistantService.normalizeURL(urlInput)
                            if let secURL = URL(string: "\(clean)/profile/security") {
                                openURL(secURL)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text("打开 HA 安全页创建令牌")
                                Image(systemName: "arrow.up.right.square")
                            }
                            .font(ConsoleTheme.data(11, weight: .bold))
                            .foregroundStyle(ConsoleTheme.neonGreen)
                        }
                        .buttonStyle(.plain)
                    }

                    SecureField("粘贴 eyJ... 开头的长期访问令牌", text: $tokenInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .umxInputStyle(focused: !tokenInput.isEmpty)

                    Text("获取路径：打开 HA 页面左下角头像 → 安全 → 页面最底部「长期访问令牌」→ 创建令牌")
                        .font(ConsoleTheme.data(11))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                }
            }
            .padding(18)
            .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)

            if !errorMessage.isEmpty {
                HStack(spacing: 8) {
                    Rectangle().fill(ConsoleTheme.error).frame(width: 4, height: 18)
                    Text(errorMessage)
                        .font(ConsoleTheme.data(12, weight: .bold))
                        .foregroundStyle(ConsoleTheme.error)
                    Spacer()
                }
                .padding(12)
                .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.g100, border: ConsoleTheme.error.opacity(0.7))
            }

            HStack(spacing: 12) {
                if !startDirectlyInForm {
                    Button("上一步") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            step = 0
                        }
                    }
                    .buttonStyle(UMXButtonStyle(variant: .secondary))
                }

                Button {
                    submitAndVerify()
                } label: {
                    HStack(spacing: 8) {
                        if isVerifying {
                            ProgressView().tint(ConsoleTheme.black)
                        }
                        Text(isVerifying ? "正在验证连接..." : "验证并添加")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(UMXButtonStyle(variant: .accent))
                .disabled(isVerifying)
            }

            Spacer()
        }
        .frame(maxWidth: 540)
    }

    private func submitAndVerify() {
        isVerifying = true
        errorMessage = ""
        Task {
            do {
                let blindCount = try await ha.verifyAndSave(
                    name: nameInput,
                    rawURL: urlInput,
                    rawToken: tokenInput
                )
                isVerifying = false
                store.showToast("已成功接入 \(ha.serverName)（发现 \(blindCount) 扇窗帘）")
                dismiss()
            } catch {
                isVerifying = false
                errorMessage = error.localizedDescription
            }
        }
    }
}
