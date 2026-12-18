import SwiftUI

/// UMX Continuous HSB Color Wheel + Exact #RRGGBB HEX Input + RGBW Fine Tuning
struct UMXColorPickerView: View {
    let title: String
    let subtitle: String
    var showWhiteChannel: Bool = true
    var defaultExpanded: Bool = false
    @Binding var red: Int
    @Binding var green: Int
    @Binding var blue: Int
    @Binding var white: Int
    let onColorCommit: (Int, Int, Int, Int) -> Void
    var onColorFinalCommit: ((Int, Int, Int, Int) -> Void)? = nil

    @State private var hue: Double = 0.0        // 0...1
    @State private var saturation: Double = 0.0 // 0...1
    @State private var brightness: Double = 1.0 // 0...1
    @State private var hexInput: String = "#FFFFFF"
    @State private var isEditingHex = false
    @State private var lastSentAt: Date = .distantPast
    @State private var isExpanded: Bool = false

    private static let quickSwatches: [(name: String, hex: String)] = [
        ("纯白", "#FFFFFF"),
        ("UMX绿", "#DAFC08"),
        ("赛博紫", "#7201FF"),
        ("科技青", "#00F0FF"),
        ("深海蓝", "#0048FF"),
        ("琥珀金", "#FF8800"),
        ("中国红", "#FF1E28"),
        ("翡翠绿", "#00E650"),
        ("品红", "#FF00CC"),
        ("暖金白", "#FFD494"),
    ]

    private var previewColor: Color {
        Color(.sRGB, red: Double(red) / 255.0, green: Double(green) / 255.0, blue: Double(blue) / 255.0, opacity: 1.0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header row with live color swatch + HEX badge + Reset + Collapse
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(previewColor)
                    .frame(width: 28, height: 28)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(ConsoleTheme.white.opacity(0.4), lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(ConsoleTheme.data(11, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(ConsoleTheme.white)
                    Text(subtitle)
                        .font(ConsoleTheme.data(10))
                        .foregroundStyle(ConsoleTheme.textMuted)
                }

                Spacer()

                UMXTag(text: formattedHex, variant: .outline)

                Button("复位原色") {
                    applyRGBW(255, 255, 255, 255, immediate: true)
                }
                .buttonStyle(UMXButtonStyle(variant: .ghost, compact: true))

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isExpanded ? "chevron.up" : "slider.horizontal.3")
                            .font(.system(size: 11, weight: .bold))
                        Text(isExpanded ? "收起色轮" : "精细色轮")
                            .font(ConsoleTheme.data(11, weight: .bold))
                    }
                    .foregroundStyle(isExpanded ? ConsoleTheme.black : ConsoleTheme.white)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .glassCard(
                        cornerRadius: ConsoleTheme.radiusControl,
                        fill: isExpanded ? ConsoleTheme.neonGreen : ConsoleTheme.g200,
                        border: isExpanded ? ConsoleTheme.neonGreen : ConsoleTheme.g300
                    )
                }
                .buttonStyle(.plain)
            }

            // Always-visible 1-tap Showroom Color Swatch Bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Self.quickSwatches, id: \.hex) { item in
                        let isSelected = isCurrentHexMatch(item.hex)
                        Button {
                            applyHexString(item.hex)
                        } label: {
                            HStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Color(hex: item.hex))
                                    .frame(width: 14, height: 14)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .stroke(Color.white.opacity(0.35), lineWidth: 1)
                                    )
                                Text(item.name)
                                    .font(ConsoleTheme.data(11, weight: .bold))
                                    .foregroundStyle(isSelected ? ConsoleTheme.black : ConsoleTheme.white)
                            }
                            .padding(.horizontal, 11)
                            .frame(height: 34)
                            .glassCard(
                                cornerRadius: ConsoleTheme.radiusControl,
                                fill: isSelected ? ConsoleTheme.neonGreen : ConsoleTheme.g100,
                                border: isSelected ? ConsoleTheme.neonGreen : ConsoleTheme.g300
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if isExpanded {
                HStack(alignment: .top, spacing: 22) {
                    // Left: Precision Circular HSB Color Wheel
                    VStack(spacing: 10) {
                        ColorWheelCanvas(hue: $hue, saturation: $saturation, brightness: brightness) {
                            syncRGBFromHSB(immediate: false)
                        } onDragEnded: {
                            syncRGBFromHSB(immediate: true)
                        }
                        .frame(width: 190, height: 190)

                        // Brightness bar under wheel
                        HStack(spacing: 8) {
                            Text("明度")
                                .font(ConsoleTheme.data(10, weight: .bold))
                                .foregroundStyle(ConsoleTheme.textMuted)
                            UMXSlider(
                                value: $brightness,
                                range: 0.05...1.0,
                                step: 0.01,
                                fillColor: previewColor,
                                onValueChanged: { _ in syncRGBFromHSB(immediate: false) },
                                onEditingEnded: { syncRGBFromHSB(immediate: true) }
                            )
                            Text("\(Int(brightness * 100))%")
                                .font(ConsoleTheme.data(10, weight: .bold))
                                .foregroundStyle(ConsoleTheme.textSecondary)
                                .frame(width: 34, alignment: .trailing)
                        }
                        .frame(width: 190)
                    }

                    // Right: Exact HEX Input + Fine RGBW Sliders + Quick Brand Pins
                    VStack(alignment: .leading, spacing: 12) {
                        // Exact HEX code input
                        HStack(spacing: 8) {
                            Text("HEX")
                                .font(ConsoleTheme.data(11, weight: .bold))
                                .foregroundStyle(ConsoleTheme.textSecondary)
                                .frame(width: 32, alignment: .leading)

                            TextField("#DAFC08", text: $hexInput)
                                .font(ConsoleTheme.data(15, weight: .bold))
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .umxInputStyle(focused: isEditingHex)
                                .onSubmit { applyHexString(hexInput) }

                            Button("应用色码") {
                                applyHexString(hexInput)
                            }
                            .buttonStyle(UMXButtonStyle(variant: .accent, compact: true))
                        }

                        // RGBW precision sliders
                        VStack(spacing: 6) {
                            channelSlider(label: "R", color: Color(hex: "#FF4444"), value: Binding(
                                get: { Double(red) },
                                set: { red = Int($0); syncHSBFromRGB(); throttledSend(immediate: false) }
                            )) {
                                throttledSend(immediate: true)
                            }

                            channelSlider(label: "G", color: ConsoleTheme.neonGreen, value: Binding(
                                get: { Double(green) },
                                set: { green = Int($0); syncHSBFromRGB(); throttledSend(immediate: false) }
                            )) {
                                throttledSend(immediate: true)
                            }

                            channelSlider(label: "B", color: Color(hex: "#38BDF8"), value: Binding(
                                get: { Double(blue) },
                                set: { blue = Int($0); syncHSBFromRGB(); throttledSend(immediate: false) }
                            )) {
                                throttledSend(immediate: true)
                            }

                            if showWhiteChannel {
                                HStack(spacing: 8) {
                                    channelSlider(label: "W", color: ConsoleTheme.white, value: Binding(
                                        get: { Double(white) },
                                        set: { white = Int($0); throttledSend(immediate: false) }
                                    )) {
                                        throttledSend(immediate: true)
                                    }
                                    Button("自动W") {
                                        white = (red == 255 && green == 255 && blue == 255) ? 255 : min(red, min(green, blue))
                                        throttledSend(immediate: true)
                                    }
                                    .font(ConsoleTheme.data(10, weight: .bold))
                                    .foregroundStyle(ConsoleTheme.white)
                                    .padding(.horizontal, 8)
                                    .frame(height: 26)
                                    .glassCard(cornerRadius: 5, fill: ConsoleTheme.g200, border: ConsoleTheme.g300)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(14)
        .glassCard(cornerRadius: ConsoleTheme.radiusCard, fill: ConsoleTheme.black, border: ConsoleTheme.divider)
        .onAppear {
            isExpanded = defaultExpanded
            syncHSBFromRGB()
            hexInput = formattedHex
        }
        .onChange(of: red) { _, _ in hexInput = formattedHex }
        .onChange(of: green) { _, _ in hexInput = formattedHex }
        .onChange(of: blue) { _, _ in hexInput = formattedHex }
    }

    private var formattedHex: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }

    private func isCurrentHexMatch(_ raw: String) -> Bool {
        let cleaned = raw.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let val = UInt64(cleaned, radix: 16) else { return false }
        let r = Int((val >> 16) & 0xFF)
        let g = Int((val >> 8) & 0xFF)
        let b = Int(val & 0xFF)
        return abs(red - r) <= 10 && abs(green - g) <= 10 && abs(blue - b) <= 10
    }

    private func channelSlider(label: String, color: Color, value: Binding<Double>, onEnded: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(ConsoleTheme.data(11, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 16, alignment: .leading)

            UMXSlider(value: value, range: 0...255, step: 1, fillColor: color, onEditingEnded: onEnded)
                .frame(height: 26)

            Text("\(Int(value.wrappedValue))")
                .font(ConsoleTheme.data(11, weight: .bold))
                .foregroundStyle(ConsoleTheme.white)
                .frame(width: 30, alignment: .trailing)
        }
    }

    private func syncRGBFromHSB(immediate: Bool) {
        let uiColor = UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1.0)
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        red = Int((r * 255).rounded())
        green = Int((g * 255).rounded())
        blue = Int((b * 255).rounded())
        // Auto-adjust W channel: pure white uses full W, saturated colors reduce W so hue stays vivid
        white = Int(((1.0 - saturation) * brightness * 255).rounded())
        hexInput = formattedHex
        throttledSend(immediate: immediate)
    }

    private func syncHSBFromRGB() {
        let uiColor = UIColor(
            red: CGFloat(red) / 255.0,
            green: CGFloat(green) / 255.0,
            blue: CGFloat(blue) / 255.0,
            alpha: 1.0
        )
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 1, a: CGFloat = 1
        uiColor.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        hue = Double(h)
        saturation = Double(s)
        brightness = max(0.05, Double(b))
    }

    private func applyHexString(_ raw: String) {
        let cleaned = raw.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let val = UInt64(cleaned, radix: 16) else {
            hexInput = formattedHex
            return
        }
        let r = Int((val >> 16) & 0xFF)
        let g = Int((val >> 8) & 0xFF)
        let b = Int(val & 0xFF)
        let w = (r == 255 && g == 255 && b == 255) ? 255 : min(r, min(g, b))
        applyRGBW(r, g, b, w, immediate: true)
    }

    private func applyRGBW(_ r: Int, _ g: Int, _ b: Int, _ w: Int, immediate: Bool) {
        red = max(0, min(255, r))
        green = max(0, min(255, g))
        blue = max(0, min(255, b))
        white = max(0, min(255, w))
        syncHSBFromRGB()
        hexInput = formattedHex
        throttledSend(immediate: immediate)
    }

    private func throttledSend(immediate: Bool) {
        let now = Date()
        if immediate || now.timeIntervalSince(lastSentAt) >= 0.12 {
            lastSentAt = now
            onColorCommit(red, green, blue, white)
        }
        if immediate {
            onColorFinalCommit?(red, green, blue, white)
        }
    }
}

// MARK: - Circular HSB Color Wheel Canvas

private struct ColorWheelCanvas: View {
    @Binding var hue: Double
    @Binding var saturation: Double
    let brightness: Double
    let onDragChanged: () -> Void
    let onDragEnded: () -> Void

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size / 2
            let center = CGPoint(x: radius, y: radius)

            let angle = hue * 2 * Double.pi
            let dist = saturation * Double(radius - 10)
            let knobX = center.x + CGFloat(cos(angle) * dist)
            let knobY = center.y + CGFloat(sin(angle) * dist)

            ZStack {
                // Full spectrum angular gradient
                Circle()
                    .fill(
                        AngularGradient(
                            gradient: Gradient(colors: [
                                Color(hue: 0.0, saturation: 1, brightness: brightness),
                                Color(hue: 1.0/6.0, saturation: 1, brightness: brightness),
                                Color(hue: 2.0/6.0, saturation: 1, brightness: brightness),
                                Color(hue: 3.0/6.0, saturation: 1, brightness: brightness),
                                Color(hue: 4.0/6.0, saturation: 1, brightness: brightness),
                                Color(hue: 5.0/6.0, saturation: 1, brightness: brightness),
                                Color(hue: 1.0, saturation: 1, brightness: brightness),
                            ]),
                            center: .center
                        )
                    )
                    // Radial white fade in center for saturation control
                    .overlay(
                        Circle()
                            .fill(
                                RadialGradient(
                                    gradient: Gradient(colors: [
                                        Color(white: brightness),
                                        Color(white: brightness, opacity: 0.0)
                                    ]),
                                    center: .center,
                                    startRadius: 0,
                                    endRadius: radius
                                )
                            )
                    )
                    .overlay(
                        Circle()
                            .stroke(ConsoleTheme.g300, lineWidth: 2)
                    )

                // Crisp UMX target ring
                Circle()
                    .fill(Color(hue: hue, saturation: saturation, brightness: brightness))
                    .frame(width: 22, height: 22)
                    .overlay(Circle().stroke(ConsoleTheme.white, lineWidth: 2.5))
                    .overlay(Circle().stroke(ConsoleTheme.black, lineWidth: 1).padding(2))
                    .position(x: knobX, y: knobY)
            }
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let dx = Double(drag.location.x - center.x)
                        let dy = Double(drag.location.y - center.y)
                        let rawDist = hypot(dx, dy)
                        let clampedDist = min(Double(radius - 4), rawDist)
                        var theta = atan2(dy, dx)
                        if theta < 0 { theta += 2 * Double.pi }
                        hue = theta / (2 * Double.pi)
                        saturation = min(1.0, max(0.0, clampedDist / Double(radius - 4)))
                        onDragChanged()
                    }
                    .onEnded { _ in
                        onDragEnded()
                    }
            )
        }
    }
}
