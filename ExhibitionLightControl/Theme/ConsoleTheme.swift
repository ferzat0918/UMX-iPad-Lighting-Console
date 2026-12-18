import SwiftUI

/// UMX Brand Design System (v1.0 · Based on UMX Brand VI 1.2)
/// Style: FUTURISM / RETRO-FUTURISM · Straight lines, strong division, mechanical aesthetic
enum ConsoleTheme {
    // MARK: - Primary Palette
    static let black = Color(hex: "#000000")
    static let white = Color(hex: "#FFFFFF")
    static let silver = Color(hex: "#D3D3D4")

    // MARK: - Accent Palette
    static let neonGreen = Color(hex: "#DAFC08")   // Primary electric signal / active state
    static let neonPurple = Color(hex: "#7201FF")  // Secondary cyber accent / AI / Arena

    // MARK: - 10-Step Gray Scale (G100 - G1000)
    static let g100 = Color(hex: "#0A0A0A")        // Card background
    static let g200 = Color(hex: "#1A1A1A")        // Elevated surface / secondary control
    static let g300 = Color(hex: "#2A2A2A")        // Input border / pressed surface
    static let g400 = Color(hex: "#3A3A3A")
    static let g500 = Color(hex: "#4A4A4A")
    static let g600 = Color(hex: "#5A5A5A")        // Text muted / disabled
    static let g700 = Color(hex: "#7A7A7A")
    static let g800 = Color(hex: "#9A9A9A")
    static let g900 = Color(hex: "#C0C0C0")
    static let g1000 = Color(hex: "#EAEAEA")

    // MARK: - Functional Tokens
    static let canvas = black                      // #000000
    static let sidebar = g100                      // #0A0A0A
    static let surface = g100                      // #0A0A0A
    static let surfaceElevated = g200              // #1A1A1A
    static let surfacePressed = g300               // #2A2A2A

    static let divider = Color(hex: "#1F1F1F")     // #1F1F1F
    static let border = divider                    // #1F1F1F
    static let borderStrong = g300                 // #2A2A2A

    static let textPrimary = white                 // #FFFFFF
    static let textSecondary = Color(hex: "#8A8A8A")
    static let textMuted = g600                    // #5A5A5A
    static let error = Color(hex: "#FF4444")       // #FF4444

    // Semantic aliases kept for clean view composition (strictly UMX tokens)
    static let gold = neonGreen                    // #DAFC08
    static let cyan = silver                       // #D3D3D4
    static let violet = neonPurple                 // #7201FF
    static let emerald = neonGreen                 // #DAFC08
    static let amber = silver                      // #D3D3D4
    static let crimson = error                     // #FF4444

    // MARK: - Radius Scale (0 / 4 / 8 / 12 / 64)
    static let radiusSquare: CGFloat = 0
    static let radiusSubtle: CGFloat = 4
    static let radiusControl: CGFloat = 8          // Buttons & Inputs
    static let radiusCard: CGFloat = 12            // Modules & Cards
    static let radiusTag: CGFloat = 14             // 28pt height tags
    static let radiusPill: CGFloat = 64

    // MARK: - Spacing Scale (4px base unit)
    static let spaceXS: CGFloat = 4
    static let spaceSM: CGFloat = 8
    static let spaceMD: CGFloat = 12
    static let spaceBase: CGFloat = 16
    static let spaceLG: CGFloat = 24
    static let spaceXL: CGFloat = 32

    static let presetColors: [String] = [
        "#000000", "#1A1A1A", "#DAFC08", "#7201FF",
        "#FFFFFF", "#D3D3D4", "#FF4444", "#2A2A2A",
        "#4A4A4A", "#7A7A7A", "#9A9A9A", "#EAEAEA"
    ]

    // MARK: - Typography Helpers (UPPERCASE headings, monospaced DATA)
    static func heading(_ size: CGFloat = 20, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func label(_ size: CGFloat = 13, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func data(_ size: CGFloat = 11, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b, a: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b, a) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF, 255)
        case 8:
            (r, g, b, a) = ((int >> 24) & 0xFF, (int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b, a) = (10, 10, 10, 255)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - UMX Mechanical Card Modifier (Radius 12 · #0A0A0A · 1px #1F1F1F)

struct UMXCardModifier: ViewModifier {
    var cornerRadius: CGFloat = ConsoleTheme.radiusCard
    var fill: Color = ConsoleTheme.g100
    var borderColor: Color = ConsoleTheme.divider
    var borderWidth: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(borderColor, lineWidth: borderWidth)
            )
    }
}

// MARK: - UMX Button Variants (Height 48 · Radius 8 · 13px Bold UPPERCASE · Tracking 2)

enum UMXButtonVariant {
    case primary     // #FFFFFF bg / #000000 text
    case secondary   // #000000 bg / #FFFFFF 1px border / #FFFFFF text
    case accent      // #DAFC08 bg / #000000 text
    case purple      // #7201FF bg / #FFFFFF text
    case danger      // #FF4444 bg / #FFFFFF text
    case ghost       // transparent / #FFFFFF text
}

struct UMXButtonStyle: ButtonStyle {
    var variant: UMXButtonVariant = .primary
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ConsoleTheme.label(compact ? 12 : 13, weight: .bold))
            .tracking(1.6)
            .textCase(.uppercase)
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, compact ? 14 : 20)
            .frame(height: compact ? 38 : 48)
            .background(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                    .fill(backgroundColor.opacity(configuration.isPressed ? 0.82 : 1.0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                    .stroke(borderColor, lineWidth: borderWidth)
            )
    }

    private var backgroundColor: Color {
        switch variant {
        case .primary: return ConsoleTheme.white
        case .secondary: return ConsoleTheme.black
        case .accent: return ConsoleTheme.neonGreen
        case .purple: return ConsoleTheme.neonPurple
        case .danger: return ConsoleTheme.error
        case .ghost: return .clear
        }
    }

    private var foregroundColor: Color {
        switch variant {
        case .primary, .accent: return ConsoleTheme.black
        case .secondary, .purple, .danger, .ghost: return ConsoleTheme.white
        }
    }

    private var borderColor: Color {
        switch variant {
        case .secondary: return ConsoleTheme.white
        case .ghost: return ConsoleTheme.divider
        default: return .clear
        }
    }

    private var borderWidth: CGFloat {
        switch variant {
        case .secondary, .ghost: return 1
        default: return 0
        }
    }
}

// MARK: - UMX Tag (Height 28 · Radius 14 · 11px Bold UPPERCASE)

struct UMXTag: View {
    enum Variant { case `default`, accent, purple, outline, error }

    let text: String
    var variant: Variant = .default

    var body: some View {
        Text(text)
            .font(ConsoleTheme.data(11, weight: .bold))
            .tracking(1.0)
            .textCase(.uppercase)
            .foregroundStyle(fg)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusTag, style: .continuous)
                    .fill(bg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusTag, style: .continuous)
                    .stroke(stroke, lineWidth: 1)
            )
    }

    private var bg: Color {
        switch variant {
        case .default: return ConsoleTheme.g200
        case .accent: return ConsoleTheme.neonGreen
        case .purple: return ConsoleTheme.neonPurple
        case .outline: return .clear
        case .error: return ConsoleTheme.error.opacity(0.16)
        }
    }

    private var fg: Color {
        switch variant {
        case .default: return ConsoleTheme.white
        case .accent: return ConsoleTheme.black
        case .purple: return ConsoleTheme.white
        case .outline: return ConsoleTheme.textSecondary
        case .error: return ConsoleTheme.error
        }
    }

    private var stroke: Color {
        switch variant {
        case .outline: return ConsoleTheme.g300
        case .error: return ConsoleTheme.error.opacity(0.6)
        default: return .clear
        }
    }
}

// MARK: - UMX Mechanical Slider (Track #1F1F1F · Fill #DAFC08 · Handle #FFFFFF)

struct UMXSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var fillColor: Color = ConsoleTheme.neonGreen
    var onEditingChanged: ((Bool) -> Void)? = nil
    var onValueChanged: ((Double) -> Void)? = nil
    var onEditingEnded: (() -> Void)? = nil

    @State private var dragging = false

    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let ratio = max(0, min(1, (value - range.lowerBound) / max(0.0001, range.upperBound - range.lowerBound)))
            let thumbX = width * ratio

            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(ConsoleTheme.divider)
                    .frame(height: 6)

                Rectangle()
                    .fill(fillColor)
                    .frame(width: thumbX, height: 6)

                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(ConsoleTheme.white)
                    .frame(width: 16, height: 26)
                    .offset(x: max(0, min(width - 16, thumbX - 8)))
            }
            .frame(height: 36)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if !dragging {
                            dragging = true
                            onEditingChanged?(true)
                        }
                        let r = max(0, min(1, drag.location.x / width))
                        let raw = range.lowerBound + r * (range.upperBound - range.lowerBound)
                        let stepped = (raw / step).rounded() * step
                        let clamped = min(range.upperBound, max(range.lowerBound, stepped))
                        if clamped != value {
                            value = clamped
                            onValueChanged?(clamped)
                        }
                    }
                    .onEnded { _ in
                        dragging = false
                        onEditingChanged?(false)
                        onEditingEnded?()
                    }
            )
        }
        .frame(height: 36)
    }
}

extension View {
    func glassCard(
        cornerRadius: CGFloat = ConsoleTheme.radiusCard,
        fill: Color = ConsoleTheme.g100,
        border: Color = ConsoleTheme.divider
    ) -> some View {
        modifier(UMXCardModifier(cornerRadius: cornerRadius, fill: fill, borderColor: border))
    }

    func umxInputStyle(focused: Bool = false) -> some View {
        self
            .font(.system(size: 15, weight: .regular))
            .foregroundStyle(ConsoleTheme.white)
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                    .fill(ConsoleTheme.black)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                    .stroke(focused ? ConsoleTheme.neonGreen : ConsoleTheme.g300, lineWidth: 1)
            )
    }
}
