import SwiftUI

struct ModulePadView: View {
    @EnvironmentObject private var store: ConsoleStore
    let module: ConsoleModule

    @State private var editingTarget: EditingButtonTarget?
    @State private var showAddPageAlert = false
    @State private var newPageName = ""

    private var modState: ModuleState? {
        store.state?.moduleState(for: module)
    }

    private var currentPageIndex: Int {
        guard let mod = modState, !mod.pages.isEmpty else { return 0 }
        return max(0, min(mod.currentPage, mod.pages.count - 1))
    }

    private var currentPage: PageState? {
        guard let mod = modState, currentPageIndex < mod.pages.count else { return nil }
        return mod.pages[currentPageIndex]
    }

    var body: some View {
        VStack(spacing: 16) {
            pageBar

            if module == .madrix {
                MadrixFaderDock()
            } else if module == .arena {
                ArenaFaderDock()
            } else if module == .timecode {
                TimecodeTransportDock()
            }

            if let page = currentPage, let mod = modState {
                padGrid(page: page, mod: mod)
            } else {
                Spacer()
                Text("NO PAGE DATA // 暂无页面数据")
                    .font(ConsoleTheme.data(13))
                    .foregroundStyle(ConsoleTheme.textMuted)
                Spacer()
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .sheet(item: $editingTarget) { target in
            ButtonEditorSheet(
                module: module,
                pageIndex: target.pageIndex,
                buttonIndex: target.buttonIndex,
                button: target.button
            )
            .environmentObject(store)
        }
        .alert("新增页面", isPresented: $showAddPageAlert) {
            TextField("页面名称（如：尾厅展区）", text: $newPageName)
            Button("取消", role: .cancel) {}
            Button("创建") {
                let name = newPageName.trimmingCharacters(in: .whitespacesAndNewlines)
                store.managePages(module: module, action: "add", name: name.isEmpty ? nil : name)
                newPageName = ""
            }
        }
    }

    // MARK: - UMX Page Tab Bar (Active #DAFC08 black text / Default #8A8A8A)

    private var pageBar: some View {
        HStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if let pages = modState?.pages {
                        ForEach(Array(pages.enumerated()), id: \.offset) { idx, pg in
                            let selected = idx == currentPageIndex
                            let activeBg = module == .arena ? ConsoleTheme.neonPurple : ConsoleTheme.neonGreen
                            let activeFg = module == .arena ? ConsoleTheme.white : ConsoleTheme.black
                            Button {
                                store.setPage(module: module, page: idx)
                            } label: {
                                Text(pg.name.uppercased())
                                    .font(ConsoleTheme.label(13, weight: .bold))
                                    .tracking(1.0)
                                    .foregroundStyle(selected ? activeFg : ConsoleTheme.textSecondary)
                                    .padding(.horizontal, 16)
                                    .frame(height: 38)
                                    .background(
                                        RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                                            .fill(selected ? activeBg : ConsoleTheme.g100)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                                            .stroke(selected ? Color.clear : ConsoleTheme.divider, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if store.isEditMode {
                        Button("+ PAGE") {
                            showAddPageAlert = true
                        }
                        .buttonStyle(UMXButtonStyle(variant: .secondary, compact: true))
                    }
                }
            }

            Spacer()

            if let mod = modState {
                UMXTag(
                    text: "ACTIVE \(mod.litCount)",
                    variant: mod.litCount > 0 ? (module == .arena ? .purple : .accent) : .outline
                )
            }
        }
    }

    // MARK: - Pad Grid (Guide Large Cards vs Full Matrix)

    @ViewBuilder
    private func padGrid(page: PageState, mod: ModuleState) -> some View {
        let indexedButtons = Array(page.buttons.enumerated())

        if store.padDisplayMode == .guide && !store.isEditMode {
            let named = indexedButtons.filter { $0.element.isNamed }
            let itemsToShow = named.isEmpty ? Array(indexedButtons.prefix(16)) : named

            ScrollView(.vertical, showsIndicators: false) {
                if named.isEmpty {
                    HStack(spacing: 10) {
                        Rectangle().fill(ConsoleTheme.neonGreen).frame(width: 4, height: 18)
                        Text("当前页尚未给按键命名，已展示前 16 个槽位；点右上角「EDIT」或切换「全矩阵」可查看和配置全部按键。")
                            .font(.system(size: 13))
                            .foregroundStyle(ConsoleTheme.textSecondary)
                        Spacer()
                    }
                    .padding(14)
                    .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
                    .padding(.bottom, 12)
                }

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 192, maximum: 260), spacing: 12)],
                    spacing: 12
                ) {
                    ForEach(itemsToShow, id: \.offset) { idx, btn in
                        GuidePadCard(
                            module: module,
                            button: btn,
                            index: idx,
                            isLit: mod.isLit(page: currentPageIndex, idx: idx)
                        ) {
                            store.pressButton(module: module, page: currentPageIndex, idx: idx)
                        }
                    }
                }
                .padding(.bottom, 20)
            }
        } else {
            let colCount = max(5, min(mod.cols, 10))
            let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: colCount)

            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(indexedButtons, id: \.offset) { idx, btn in
                        MatrixPadCell(
                            module: module,
                            button: btn,
                            index: idx,
                            isLit: mod.isLit(page: currentPageIndex, idx: idx),
                            isEditMode: store.isEditMode
                        ) {
                            if store.isEditMode {
                                editingTarget = EditingButtonTarget(pageIndex: currentPageIndex, buttonIndex: idx, button: btn)
                            } else {
                                store.pressButton(module: module, page: currentPageIndex, idx: idx)
                            }
                        }
                    }
                }
                .padding(.bottom, 20)
            }
        }
    }
}

struct EditingButtonTarget: Identifiable {
    let id = UUID()
    let pageIndex: Int
    let buttonIndex: Int
    let button: ButtonItem
}

// MARK: - UMX Guide Large Pad Card (Radius 12 · #0A0A0A · #1F1F1F · Active #DAFC08)

private struct GuidePadCard: View {
    let module: ConsoleModule
    let button: ButtonItem
    let index: Int
    let isLit: Bool
    let action: () -> Void

    private var activeAccent: Color {
        module == .arena ? ConsoleTheme.neonPurple : ConsoleTheme.neonGreen
    }

    private var activeFg: Color {
        module == .arena ? ConsoleTheme.white : ConsoleTheme.black
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(String(format: "CH-%02d", index + 1))
                        .font(ConsoleTheme.data(11, weight: .bold))
                        .foregroundStyle(isLit ? activeFg : ConsoleTheme.textMuted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: ConsoleTheme.radiusSubtle, style: .continuous)
                                .fill(isLit ? activeAccent : ConsoleTheme.g200)
                        )

                    Spacer()

                    HStack(spacing: 6) {
                        Rectangle()
                            .fill(isLit ? activeAccent : ConsoleTheme.g400)
                            .frame(width: 7, height: 7)
                        Text(isLit ? "ON" : "IDLE")
                            .font(ConsoleTheme.data(10, weight: .bold))
                            .tracking(1.0)
                            .foregroundStyle(isLit ? activeAccent : ConsoleTheme.textMuted)
                    }
                }

                Spacer(minLength: 4)

                Text(button.displayName)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(ConsoleTheme.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack {
                    if let subtitle = subtitleText {
                        Text(subtitle)
                            .font(ConsoleTheme.data(10, weight: .regular))
                            .foregroundStyle(ConsoleTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if button.hasCustomColor {
                        Rectangle()
                            .fill(Color(hex: button.color))
                            .frame(width: 14, height: 4)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 122, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusCard, style: .continuous)
                    .fill(isLit ? ConsoleTheme.g200 : ConsoleTheme.g100)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusCard, style: .continuous)
                    .stroke(isLit ? activeAccent : ConsoleTheme.divider, lineWidth: isLit ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var subtitleText: String? {
        switch module {
        case .lighting:
            if let m = button.midi, let val = m.value {
                return "\((m.type ?? "cc").uppercased()) \(val) // \(m.gate == "flash" ? "FLASH" : "TOGGLE")"
            }
        case .madrix:
            if let m = button.madrix {
                return "STORAGE \(m.storage ?? 1) · PLACE \(m.place ?? 1)"
            }
        case .arena:
            if let a = button.arena {
                return "L\(a.layer ?? 1) · CLIP \(a.clip ?? 1)"
            }
        case .timecode:
            return button.audio?.name ?? "NO AUDIO BOUND"
        case .rs485:
            if let code = button.code, !code.isEmpty { return "HEX // \(code)" }
        }
        return button.comment?.isEmpty == false ? button.comment : nil
    }
}

// MARK: - UMX Full Matrix Cell (10×10 / 5×5)

private struct MatrixPadCell: View {
    let module: ConsoleModule
    let button: ButtonItem
    let index: Int
    let isLit: Bool
    let isEditMode: Bool
    let action: () -> Void

    private var activeAccent: Color {
        module == .arena ? ConsoleTheme.neonPurple : ConsoleTheme.neonGreen
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                HStack {
                    Text(String(format: "%02d", index + 1))
                        .font(ConsoleTheme.data(10, weight: .bold))
                        .foregroundStyle(isLit ? activeAccent : ConsoleTheme.textMuted)
                    Spacer()
                    if isEditMode {
                        Image(systemName: "pencil")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(ConsoleTheme.neonGreen)
                    } else if isLit {
                        Rectangle()
                            .fill(activeAccent)
                            .frame(width: 6, height: 6)
                    }
                }
                Spacer(minLength: 0)
                Text(button.isNamed ? button.name : "—")
                    .font(.system(size: 12, weight: button.isNamed ? .semibold : .regular))
                    .foregroundStyle(button.isNamed ? ConsoleTheme.white : ConsoleTheme.textMuted.opacity(0.45))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 66)
            .background(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                    .fill(isLit ? ConsoleTheme.g200 : ConsoleTheme.g100)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                    .stroke(
                        isEditMode ? ConsoleTheme.neonGreen.opacity(0.6) : (isLit ? activeAccent : ConsoleTheme.divider),
                        lineWidth: isLit ? 2 : 1
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - UMX Madrix Fader Dock

private struct MadrixFaderDock: View {
    @EnvironmentObject private var store: ConsoleStore
    @State private var masterVal: Double = 255
    @State private var speedVal: Double = 1.0

    private var madrix: MadrixDeviceState? { store.state?.devices?.madrix }

    var body: some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("MASTER // 主亮度")
                        .font(ConsoleTheme.data(11, weight: .bold))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                    Spacer()
                    Text("\(Int(masterVal)) / 255")
                        .font(ConsoleTheme.data(12, weight: .bold))
                        .foregroundStyle(ConsoleTheme.neonGreen)
                }
                // 下限 1：线上旧版后端 setMaster 存在 `0 || 255` 弹回满亮问题；彻底灭灯请用「黑场」
                UMXSlider(value: $masterVal, range: 1...255, step: 1, fillColor: ConsoleTheme.neonGreen) {
                    store.setMadrixFader(type: "master", value: Int(masterVal))
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("SPEED // 播放速度")
                        .font(ConsoleTheme.data(11, weight: .bold))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                    Spacer()
                    Text(String(format: "%.2fX", speedVal))
                        .font(ConsoleTheme.data(12, weight: .bold))
                        .foregroundStyle(ConsoleTheme.neonGreen)
                }
                UMXSlider(value: $speedVal, range: 0.1...4.0, step: 0.05, fillColor: ConsoleTheme.neonGreen) {
                    store.setMadrixFader(type: "speed", value: speedVal)
                }
            }

            let isBlackout = madrix?.blackout == true
            Button(isBlackout ? "BLACKOUT ON" : "BLACKOUT") {
                store.setMadrixFader(type: "blackout", value: !isBlackout)
            }
            .buttonStyle(UMXButtonStyle(variant: isBlackout ? .danger : .secondary))
        }
        .padding(16)
        .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
        .onAppear { syncValues() }
        .onChange(of: madrix?.master) { _, _ in syncValues() }
        .onChange(of: madrix?.speed) { _, _ in syncValues() }
    }

    private func syncValues() {
        if let m = madrix?.master { masterVal = m }
        if let s = madrix?.speed { speedVal = s }
    }
}

// MARK: - UMX Arena Fader Dock

private struct ArenaFaderDock: View {
    @EnvironmentObject private var store: ConsoleStore
    @State private var masterVal: Double = 255

    private var arena: ArenaDeviceState? { store.state?.devices?.arena }

    var body: some View {
        HStack(spacing: 18) {
            Text("ARENA MASTER // 总输出")
                .font(ConsoleTheme.data(11, weight: .bold))
                .foregroundStyle(ConsoleTheme.textSecondary)

            UMXSlider(value: $masterVal, range: 0...255, step: 1, fillColor: ConsoleTheme.neonPurple) {
                store.setArenaFader(type: "master", value: masterVal)
            }

            Text("\(Int((masterVal / 255.0) * 100))%")
                .font(ConsoleTheme.data(13, weight: .bold))
                .foregroundStyle(ConsoleTheme.white)
                .frame(width: 48, alignment: .trailing)
        }
        .padding(16)
        .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
        .onAppear { if let m = arena?.master { masterVal = m } }
        .onChange(of: arena?.master) { _, newVal in if let m = newVal { masterVal = m } }
    }
}

// MARK: - UMX Timecode Transport Dock

private struct TimecodeTransportDock: View {
    @EnvironmentObject private var store: ConsoleStore
    @State private var scrubPos: Double = 0
    @State private var isScrubbing = false

    private var transport: TransportState? { store.state?.transport }

    var body: some View {
        let isPlaying = transport?.playing == true
        let duration = max(1, transport?.duration ?? 1)
        let position = isScrubbing ? scrubPos : (transport?.position ?? 0)

        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Button(isPlaying ? "PAUSE" : "PLAY") {
                    store.sendTransport(cmd: isPlaying ? "pause" : "play")
                }
                .buttonStyle(UMXButtonStyle(variant: .accent, compact: true))

                Button("STOP") {
                    store.sendTransport(cmd: "stop")
                }
                .buttonStyle(UMXButtonStyle(variant: .secondary, compact: true))

                VStack(alignment: .leading, spacing: 3) {
                    Text(currentTrackTitle)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(ConsoleTheme.white)
                        .lineLimit(1)
                    HStack(spacing: 10) {
                        Text("\(formatTime(position)) / \(formatTime(transport?.duration ?? 0))")
                            .font(ConsoleTheme.data(12))
                            .foregroundStyle(ConsoleTheme.textSecondary)
                        if let mtc = transport?.mtcOut, !mtc.isEmpty {
                            UMXTag(text: "MTC \(mtc)", variant: .accent)
                        }
                    }
                }

                Spacer()
            }

            UMXSlider(
                value: Binding(
                    get: { min(duration, max(0, position)) },
                    set: {
                        isScrubbing = true
                        scrubPos = $0
                    }
                ),
                range: 0...duration,
                step: 0.5,
                fillColor: ConsoleTheme.neonGreen
            ) {
                isScrubbing = false
                store.sendTransport(cmd: "seek", data: ["position": scrubPos])
            }
        }
        .padding(16)
        .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.g100, border: ConsoleTheme.divider)
    }

    private var currentTrackTitle: String {
        if let file = transport?.file, !file.isEmpty {
            return (file as NSString).lastPathComponent
        }
        return "SELECT TIMECODE TRACK // 请选择下方时间码曲目"
    }

    private func formatTime(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}
