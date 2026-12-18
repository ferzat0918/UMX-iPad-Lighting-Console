import SwiftUI

struct ButtonEditorSheet: View {
    @EnvironmentObject private var store: ConsoleStore
    @Environment(\.dismiss) private var dismiss

    let module: ConsoleModule
    let pageIndex: Int
    let buttonIndex: Int
    let button: ButtonItem

    @State private var name: String = ""
    @State private var colorHex: String = "#000000"
    @State private var comment: String = ""

    // Module-specific fields
    @State private var midiType: String = "cc"
    @State private var midiChannel: Int = 0
    @State private var midiValue: Int = 1
    @State private var midiGate: String = "toggle"

    @State private var madrixStorage: Int = 1
    @State private var madrixPlace: Int = 1

    @State private var arenaLayer: Int = 1
    @State private var arenaClip: Int = 1

    @State private var rsCode: String = ""
    @State private var rsRCode: String = ""
    @State private var tcOffset: String = "0"

    var body: some View {
        NavigationStack {
            Form {
                Section("基础信息（按键 #\(buttonIndex + 1)）") {
                    TextField("按键名称（如：迎宾全亮）", text: $name)
                    TextField("备注说明", text: $comment)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("按键颜色")
                            .font(.subheadline)
                            .foregroundStyle(ConsoleTheme.textSecondary)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 10) {
                            ForEach(ConsoleTheme.presetColors, id: \.self) { hex in
                                Button {
                                    colorHex = hex
                                } label: {
                                    Circle()
                                        .fill(Color(hex: hex))
                                        .frame(width: 34, height: 34)
                                        .overlay(
                                            Circle()
                                                .stroke(colorHex.lowercased() == hex.lowercased() ? ConsoleTheme.gold : ConsoleTheme.borderStrong, lineWidth: colorHex.lowercased() == hex.lowercased() ? 3 : 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }

                switch module {
                case .lighting:
                    Section("MIDI 触发参数") {
                        Picker("类型", selection: $midiType) {
                            Text("CC").tag("cc")
                            Text("Note").tag("note")
                        }
                        Stepper("通道：\(midiChannel + 1)", value: $midiChannel, in: 0...15)
                        Stepper("编号：\(midiValue)", value: $midiValue, in: 0...2032)
                        Picker("触发模式", selection: $midiGate) {
                            Text("保持 (Toggle)").tag("toggle")
                            Text("点动 (Flash)").tag("flash")
                        }
                    }

                case .madrix:
                    Section("Madrix 存储位") {
                        Stepper("Storage：\(madrixStorage)", value: $madrixStorage, in: 1...256)
                        Stepper("Place：\(madrixPlace)", value: $madrixPlace, in: 1...100)
                    }

                case .arena:
                    Section("Resolume Arena 片段") {
                        Stepper("Layer：\(arenaLayer)", value: $arenaLayer, in: 1...99)
                        Stepper("Clip：\(arenaClip)", value: $arenaClip, in: 1...99)
                    }

                case .rs485:
                    Section("RS485 串口指令（HEX）") {
                        TextField("发送码值（如 01 05 00 00 FF 00）", text: $rsCode)
                            .font(.system(.body, design: .monospaced))
                        TextField("接收反馈码值（可选）", text: $rsRCode)
                            .font(.system(.body, design: .monospaced))
                    }

                case .timecode:
                    Section("时间码偏移（秒）") {
                        TextField("偏移秒数（可填负数，如 -0.5）", text: $tcOffset)
                            .keyboardType(.numbersAndPunctuation)
                    }
                }
            }
            .navigationTitle("编辑按键")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        save()
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .onAppear(perform: loadInitial)
        .preferredColorScheme(.dark)
    }

    private func loadInitial() {
        name = button.name
        colorHex = button.color.isEmpty ? "#000000" : button.color
        comment = button.comment ?? ""

        if let m = button.midi {
            midiType = m.type ?? "cc"
            midiChannel = m.channel ?? 0
            midiValue = m.value ?? (buttonIndex + 1)
            midiGate = m.gate ?? "toggle"
        }
        if let mx = button.madrix {
            madrixStorage = mx.storage ?? 1
            madrixPlace = mx.place ?? (buttonIndex + 1)
        }
        if let ar = button.arena {
            arenaLayer = ar.layer ?? 1
            arenaClip = ar.clip ?? (buttonIndex + 1)
        }
        rsCode = button.code ?? ""
        rsRCode = button.rcode ?? ""
        tcOffset = String(button.offset ?? 0)
    }

    private func save() {
        var patch: [String: Any] = [
            "name": name,
            "color": colorHex,
            "comment": comment
        ]
        switch module {
        case .lighting:
            patch["midi"] = [
                "type": midiType,
                "channel": midiChannel,
                "value": midiValue,
                "velocity": button.midi?.velocity ?? 127,
                "gate": midiGate
            ]
        case .madrix:
            patch["madrix"] = ["storage": madrixStorage, "place": madrixPlace]
        case .arena:
            patch["arena"] = ["layer": arenaLayer, "clip": arenaClip]
        case .rs485:
            patch["code"] = rsCode
            patch["rcode"] = rsRCode
        case .timecode:
            patch["offset"] = Double(tcOffset) ?? 0
        }
        store.editButton(module: module, page: pageIndex, idx: buttonIndex, patch: patch)
    }
}
