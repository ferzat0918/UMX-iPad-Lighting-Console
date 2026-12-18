import SwiftUI

struct AIAssistantView: View {
    @EnvironmentObject private var store: ConsoleStore
    @StateObject private var speech = SpeechRecognizerService()
    @State private var inputText: String = ""

    private struct QuickCommandGroup: Identifiable {
        let id: String
        let title: String
        let commands: [(label: String, prompt: String, isAccent: Bool, isDanger: Bool)]
    }

    private let quickGroups: [QuickCommandGroup] = [
        QuickCommandGroup(
            id: "global",
            title: "GLOBAL & SHOW // 全局与开场秀",
            commands: [
                ("迎宾全亮模式", "开启迎宾全亮模式", true, false),
                ("播放开场秀", "播放开场秀", false, false),
                ("停止开场秀", "停止开场秀", false, false),
                ("一键关闭全部设备", "一键关闭展厅全部设备", false, true),
            ]
        ),
        QuickCommandGroup(
            id: "color",
            title: "COLOR & LIGHTS // 调色与灯具",
            commands: [
                ("全场调成科技青", "全场灯光和大屏调成科技青", false, false),
                ("全场调成赛博紫", "全场调成赛博紫", false, false),
                ("关闭出风口灯光", "关闭出风口灯光", false, false),
                ("恢复全场纯白原色", "恢复全场纯白原色", false, false),
            ]
        ),
        QuickCommandGroup(
            id: "media",
            title: "MEDIA & FOG // 天幕·大屏·烟雾",
            commands: [
                ("天幕：中心圆环涟漪", "天幕切到中心圆环涟漪", false, false),
                ("大屏：品牌主标识", "大屏播放品牌主标识", false, false),
                ("烟雾 20% · 3分钟停", "烟雾开到20%，3分钟自动停", false, false),
                ("一键停止喷烟", "一键停止喷烟", false, true),
            ]
        ),
        QuickCommandGroup(
            id: "curtain",
            title: "CURTAINS & STATUS // 窗帘与状态",
            commands: [
                ("窗帘：全遮光演艺", "窗帘切换为全遮光演艺", false, false),
                ("窗帘：柔光迎宾", "窗帘切换为柔光迎宾", false, false),
                ("窗帘：全通透升起", "窗帘全部升起通透采光", false, false),
                ("查看展厅全部状态", "查看当前展厅所有设备状态", true, false),
            ]
        ),
        QuickCommandGroup(
            id: "schedules",
            title: "TIMERS & CRON // 定时与排程",
            commands: [
                ("3分钟后打开全部窗帘", "3分钟后打开全部窗帘", true, false),
                ("10分钟后一键全关", "10分钟后一键关闭展厅全部设备", false, false),
                ("每天 09:00 迎宾全亮", "每天早上9点开启迎宾全亮并把窗帘调成柔光迎宾", false, false),
                ("查看所有定时任务", "查看当前所有定时任务", false, false),
            ]
        ),
    ]

    private var selectedModelDisplayName: String {
        if let found = store.availableAIModels.first(where: { $0.id == store.selectedAIModel }) {
            return found.label.components(separatedBy: "·").first?.trimmingCharacters(in: .whitespaces) ?? found.id
        }
        return store.selectedAIModel
    }

    var body: some View {
        HStack(spacing: 16) {
            // Left: AI Command & Voice Stream
            VStack(spacing: 12) {
                aiEngineHeaderBar

                if !store.activeSchedules.isEmpty {
                    activeSchedulesPanel
                }

                if let seq = store.state?.seq, seq.isRunning {
                    sequenceCard(seq)
                }

                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 12) {
                            ForEach(store.aiMessages) { msg in
                                messageBubble(msg)
                                    .id(msg.id)
                            }
                            if store.isAISending {
                                HStack(spacing: 10) {
                                    ProgressView().tint(ConsoleTheme.neonPurple)
                                    Text("EXECUTING VIA PVE LITELLM // AI 正在调用展厅接口...")
                                        .font(ConsoleTheme.data(12, weight: .bold))
                                        .foregroundStyle(ConsoleTheme.textSecondary)
                                    Spacer()
                                }
                                .padding(14)
                                .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.neonPurple)
                                .id("thinking")
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .onChange(of: store.aiMessages.count) { _, _ in
                        if let last = store.aiMessages.last {
                            withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }

                if speech.isRecording || speech.errorMessage != nil {
                    HStack(spacing: 10) {
                        Rectangle()
                            .fill(speech.isRecording ? ConsoleTheme.neonGreen : ConsoleTheme.error)
                            .frame(width: 6, height: 18)
                        if speech.isRecording {
                            Text(speech.transcript.isEmpty ? "LISTENING // 正在聆听语音指令..." : speech.transcript)
                                .font(ConsoleTheme.data(13, weight: .bold))
                                .foregroundStyle(ConsoleTheme.white)
                        } else if let err = speech.errorMessage {
                            Text(err)
                                .font(ConsoleTheme.data(12))
                                .foregroundStyle(ConsoleTheme.error)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .glassCard(
                        cornerRadius: ConsoleTheme.radiusControl,
                        fill: ConsoleTheme.g100,
                        border: speech.isRecording ? ConsoleTheme.neonGreen : ConsoleTheme.error
                    )
                }

                HStack(spacing: 10) {
                    Button {
                        speech.toggleRecording { finalText in
                            inputText = finalText
                            sendCurrent()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: speech.isRecording ? "stop.fill" : "mic.fill")
                            Text(speech.isRecording ? "SEND VOICE" : "VOICE")
                        }
                    }
                    .buttonStyle(UMXButtonStyle(variant: speech.isRecording ? .danger : .accent))

                    TextField("输入指令：3分钟后打开窗帘 / 每天9点迎宾全亮 / 全场调成科技青", text: $inputText)
                        .umxInputStyle(focused: !inputText.isEmpty)
                        .onSubmit { sendCurrent() }

                    Button("SEND") {
                        sendCurrent()
                    }
                    .buttonStyle(UMXButtonStyle(variant: .purple))
                    .disabled(inputText.trimmingCharacters(in: .whitespaces).isEmpty || store.isAISending)
                }
            }
            .frame(maxWidth: .infinity)

            // Right: Real Showroom AI Quick Commands Rail
            VStack(alignment: .leading, spacing: 12) {
                Text("QUICK AI CONTROLS // 展厅快捷口令")
                    .font(ConsoleTheme.data(11, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(ConsoleTheme.textSecondary)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(quickGroups) { group in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(group.title)
                                    .font(ConsoleTheme.data(10, weight: .bold))
                                    .tracking(1.1)
                                    .foregroundStyle(ConsoleTheme.textMuted)

                                ForEach(group.commands, id: \.prompt) { item in
                                    Button {
                                        store.sendAIMessage(item.prompt)
                                    } label: {
                                        HStack(spacing: 8) {
                                            Rectangle()
                                                .fill(item.isDanger ? ConsoleTheme.error : (item.isAccent ? ConsoleTheme.neonGreen : ConsoleTheme.neonPurple))
                                                .frame(width: 3, height: 18)
                                            Text(item.label)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(ConsoleTheme.white)
                                                .lineLimit(1)
                                            Spacer()
                                            Image(systemName: "arrow.up.right")
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundStyle(item.isDanger ? ConsoleTheme.error : (item.isAccent ? ConsoleTheme.neonGreen : ConsoleTheme.textMuted))
                                        }
                                        .padding(.horizontal, 12)
                                        .frame(height: 42)
                                        .glassCard(
                                            cornerRadius: ConsoleTheme.radiusControl,
                                            fill: ConsoleTheme.g100,
                                            border: item.isDanger ? ConsoleTheme.error.opacity(0.45) : ConsoleTheme.divider
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(store.isAISending)
                                }
                            }
                        }

                        // Optional legacy :8338 scene table (only shown when non-empty)
                        let sceneNames = store.state?.scenes?.sceneNames ?? []
                        if !sceneNames.isEmpty {
                            Rectangle().fill(ConsoleTheme.divider).frame(height: 1).padding(.vertical, 4)

                            Text("LEGACY SCENES // 旧控台场景表")
                                .font(ConsoleTheme.data(10, weight: .bold))
                                .tracking(1.1)
                                .foregroundStyle(ConsoleTheme.textMuted)

                            ForEach(sceneNames, id: \.self) { name in
                                Button {
                                    store.sendAIMessage("切换到\(name)")
                                } label: {
                                    HStack {
                                        Text(name)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(ConsoleTheme.white)
                                        Spacer()
                                        Image(systemName: "arrow.up.right")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(ConsoleTheme.neonGreen)
                                    }
                                    .padding(.horizontal, 12)
                                    .frame(height: 40)
                                    .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .frame(width: 300)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    private var aiEngineHeaderBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Rectangle()
                    .fill(store.connectionStatus == .demo ? ConsoleTheme.silver : (store.isGatewayAIReady ? ConsoleTheme.neonGreen : ConsoleTheme.error))
                    .frame(width: 6, height: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.connectionStatus == .demo
                         ? "DEMO MODE // 本地模拟"
                         : (store.isGatewayAIReady ? "PVE LITELLM // 统一网关在线" : "AI GATEWAY // 网关离线"))
                        .font(ConsoleTheme.data(11, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(ConsoleTheme.white)
                    Text("直调现有总控接口 · 灯光 / 天幕 / 大屏 / 开场秀 / 烟雾 / 34路窗帘")
                        .font(.system(size: 11))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                }
            }

            Spacer()

            Menu {
                ForEach(store.availableAIModels) { option in
                    Button {
                        store.selectedAIModel = option.id
                    } label: {
                        HStack {
                            Text(option.label)
                            if option.id == store.selectedAIModel {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "cpu")
                        .font(.system(size: 11, weight: .bold))
                    Text(selectedModelDisplayName)
                        .font(ConsoleTheme.data(11, weight: .bold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(ConsoleTheme.white)
                .padding(.horizontal, 12)
                .frame(height: 34)
                .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: ConsoleTheme.neonPurple)
            }

            Button("CLEAR") {
                store.clearAIMessages()
            }
            .buttonStyle(UMXButtonStyle(variant: .ghost, compact: true))
            .disabled(store.aiMessages.count <= 1 || store.isAISending)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
    }

    private var activeSchedulesPanel: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let nowSec = context.date.timeIntervalSince1970
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    HStack(spacing: 8) {
                        Rectangle()
                            .fill(ConsoleTheme.neonPurple)
                            .frame(width: 4, height: 16)
                        Text("ACTIVE SCHEDULES // 定时与周期排程 (\(store.activeSchedules.count))")
                            .font(ConsoleTheme.data(11, weight: .bold))
                            .tracking(1.1)
                            .foregroundStyle(ConsoleTheme.white)
                    }
                    Spacer()
                    if store.activeSchedules.count >= 2 {
                        Button("CANCEL ALL") {
                            store.cancelAllSchedules()
                        }
                        .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
                    }
                }

                VStack(spacing: 8) {
                    ForEach(store.activeSchedules) { job in
                        let remainSec = max(0, Int((job.nextRunMs / 1000.0) - nowSec))
                        HStack(spacing: 10) {
                            UMXTag(
                                text: job.isCron ? "CRON" : "TIMER",
                                variant: job.isCron ? .purple : .accent
                            )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(job.title)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(job.isEnabled ? ConsoleTheme.white : ConsoleTheme.textMuted)
                                    .lineLimit(1)
                                Text(scheduleSubtitle(job: job, remainSec: remainSec))
                                    .font(ConsoleTheme.data(11))
                                    .foregroundStyle(job.isEnabled ? ConsoleTheme.textSecondary : ConsoleTheme.textMuted)
                                    .lineLimit(1)
                            }

                            Spacer()

                            if job.isCron {
                                Button(job.isEnabled ? "PAUSE" : "RESUME") {
                                    store.toggleCronSchedule(id: job.id, enabled: !job.isEnabled)
                                }
                                .buttonStyle(UMXButtonStyle(variant: .secondary, compact: true))
                            }

                            Button("取消") {
                                store.cancelSchedule(id: job.id)
                            }
                            .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .glassCard(
                            cornerRadius: ConsoleTheme.radiusControl,
                            fill: ConsoleTheme.black,
                            border: job.isEnabled ? (job.isCron ? ConsoleTheme.neonPurple.opacity(0.6) : ConsoleTheme.neonGreen.opacity(0.6)) : ConsoleTheme.divider
                        )
                    }
                }
            }
            .padding(12)
            .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
        }
    }

    private func scheduleSubtitle(job: GatewayScheduleItem, remainSec: Int) -> String {
        if job.isCron {
            let desc = job.cronHuman ?? job.cron ?? "周期"
            return job.isEnabled ? "\(desc) · 下次 \(job.nextRunText) · \(job.actionSummary)" : "已暂停 · \(desc)"
        }
        let h = remainSec / 3600
        let m = (remainSec % 3600) / 60
        let s = remainSec % 60
        let cd = h > 0 ? String(format: "%02d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
        return "\(cd) 后执行 (\(job.nextRunText)) · \(job.actionSummary)"
    }

    private func sendCurrent() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        inputText = ""
        store.sendAIMessage(text)
    }

    private func sequenceCard(_ seq: SequenceState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                UMXTag(text: "RUNNING", variant: .accent)
                Text(seq.scene?.isEmpty == false ? seq.scene! : (seq.desc ?? "时序执行中"))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(ConsoleTheme.white)
                Spacer()
                if seq.loop == true {
                    Text("LOOP R\(seq.rounds ?? 1)")
                        .font(ConsoleTheme.data(11, weight: .bold))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                }
                Button("STOP") {
                    store.stopSequence()
                }
                .buttonStyle(UMXButtonStyle(variant: .danger, compact: true))
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(ConsoleTheme.divider).frame(height: 4)
                    Rectangle()
                        .fill(ConsoleTheme.neonGreen)
                        .frame(width: geo.size.width * seq.progress, height: 4)
                }
            }
            .frame(height: 4)
        }
        .padding(14)
        .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.neonGreen)
    }

    private func messageBubble(_ msg: AIChatMessage) -> some View {
        let isUser = msg.role == "user"
        return HStack {
            if isUser { Spacer(minLength: 80) }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(isUser ? "OPERATOR" : "UMX AI")
                        .font(ConsoleTheme.data(9, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(isUser ? ConsoleTheme.black.opacity(0.65) : ConsoleTheme.neonPurple)
                    if !isUser, let tag = msg.modelTag, !tag.isEmpty {
                        Text(tag.uppercased())
                            .font(ConsoleTheme.data(9, weight: .bold))
                            .foregroundStyle(ConsoleTheme.textMuted)
                    }
                    if !isUser, let ms = msg.latencyMs, ms > 0 {
                        Text("\(ms)MS")
                            .font(ConsoleTheme.data(9, weight: .bold))
                            .foregroundStyle(ConsoleTheme.neonGreen)
                    }
                }

                Text(msg.content)
                    .font(.system(size: 15))
                    .foregroundStyle(isUser ? ConsoleTheme.black : ConsoleTheme.white)
                    .textSelection(.enabled)

                if let items = msg.traceItems, !items.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(items, id: \.self) { item in
                            UMXTag(text: item, variant: item.hasPrefix("✗") ? .error : .accent)
                        }
                    }
                } else if let trace = msg.traceSummary {
                    UMXTag(text: trace, variant: .accent)
                }

                if let pending = msg.pendingActions, !pending.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("CONFIRMATION REQUIRED // 需人工确认")
                            .font(ConsoleTheme.data(10, weight: .bold))
                            .foregroundStyle(ConsoleTheme.neonGreen)
                        ForEach(pending) { act in
                            HStack {
                                Text(act.displayText)
                                    .font(.system(size: 13))
                                    .foregroundStyle(ConsoleTheme.white)
                                Spacer()
                                Button("CANCEL") { store.confirmAIAction(id: act.id, approve: false) }
                                    .buttonStyle(UMXButtonStyle(variant: .ghost, compact: true))
                                Button("CONFIRM") { store.confirmAIAction(id: act.id, approve: true) }
                                    .buttonStyle(UMXButtonStyle(variant: .accent, compact: true))
                            }
                        }
                    }
                    .padding(12)
                    .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: ConsoleTheme.g300)
                }
            }
            .padding(15)
            .background(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusCard, style: .continuous)
                    .fill(isUser ? ConsoleTheme.neonGreen : ConsoleTheme.g100)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusCard, style: .continuous)
                    .stroke(isUser ? Color.clear : ConsoleTheme.divider, lineWidth: 1)
            )

            if !isUser { Spacer(minLength: 80) }
        }
    }
}
