import SwiftUI

/// Engineering & Diagnostics Hub:
/// Houses LAN Auto-Scan / Server Settings AND Raw 5-Module Matrix + Button Editor
/// Keeps daily exhibition operators completely insulated from low-level protocols.
struct EngineeringView: View {
    @EnvironmentObject private var store: ConsoleStore
    @State private var tab: Int = 0 // 0 = 局域网与连接设置, 1 = 原始矩阵与按键编辑
    @State private var selectedRawModule: ConsoleModule = .lighting

    var body: some View {
        VStack(spacing: 0) {
            // Top Sub-navigation bar
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    tabPill("连接与硬件诊断", index: 0)
                    tabPill("原始矩阵与按键编辑", index: 1)
                }
                .padding(3)
                .glassCard(cornerRadius: ConsoleTheme.radiusControl, fill: ConsoleTheme.black, border: ConsoleTheme.divider)

                if tab == 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(ConsoleModule.allCases) { mod in
                                let active = selectedRawModule == mod
                                Button {
                                    selectedRawModule = mod
                                } label: {
                                    Text(mod.shortTitle.uppercased())
                                        .font(ConsoleTheme.data(11, weight: .bold))
                                        .foregroundStyle(active ? ConsoleTheme.black : ConsoleTheme.textSecondary)
                                        .padding(.horizontal, 12)
                                        .frame(height: 32)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(active ? ConsoleTheme.neonGreen : ConsoleTheme.g100)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .stroke(active ? Color.clear : ConsoleTheme.divider, lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Spacer()

                    Button(store.isEditMode ? "DONE EDITING" : "EDIT BUTTONS") {
                        store.isEditMode.toggle()
                    }
                    .buttonStyle(UMXButtonStyle(variant: store.isEditMode ? .accent : .secondary, compact: true))
                } else {
                    Spacer()
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(ConsoleTheme.g100)
            .overlay(alignment: .bottom) {
                Rectangle().fill(ConsoleTheme.divider).frame(height: 1)
            }

            if tab == 0 {
                SettingsView()
            } else {
                ModulePadView(module: selectedRawModule)
                    .onAppear { store.padDisplayMode = .matrix }
            }
        }
    }

    private func tabPill(_ title: String, index: Int) -> some View {
        let active = tab == index
        return Button {
            tab = index
        } label: {
            Text(title)
                .font(ConsoleTheme.label(12, weight: .bold))
                .foregroundStyle(active ? ConsoleTheme.black : ConsoleTheme.textSecondary)
                .padding(.horizontal, 14)
                .frame(height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(active ? ConsoleTheme.neonGreen : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }
}
