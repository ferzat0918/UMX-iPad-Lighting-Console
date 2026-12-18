import SwiftUI
import UIKit

// MARK: - Shared Full-Bleed Zero-Margin Visual Effect Card

struct EffectRenameTarget: Identifiable {
    let id: String // customKey
    let defaultTitle: String
}

struct UMXVisualEffectCard<Preview: View>: View {
    let customKey: String
    let defaultTitle: String
    let resolvedTitle: String
    let hasCustomTitle: Bool
    let subtitle: String
    let slotCode: String
    let motionBadge: String?
    let isActive: Bool
    let activeAccent: Color
    let activeForeground: Color
    let previewAspect: CGFloat
    let onTap: () -> Void
    let onRequestRename: () -> Void
    let onResetTitle: () -> Void
    @ViewBuilder let preview: (CGSize) -> Preview

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 0) {
                // Full-bleed edge-to-edge preview viewport (ZERO left/right/top blank margins)
                Color.clear
                    .aspectRatio(previewAspect, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .overlay {
                        GeometryReader { geo in
                            preview(geo.size)
                                .frame(width: geo.size.width, height: geo.size.height)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        if let motionBadge, !motionBadge.isEmpty {
                            Text(motionBadge)
                                .font(ConsoleTheme.data(9, weight: .bold))
                                .foregroundStyle(ConsoleTheme.white.opacity(0.92))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(ConsoleTheme.black.opacity(0.72))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .stroke(Color.white.opacity(0.14), lineWidth: 0.75)
                                )
                                .padding(7)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if isActive {
                            Text("LIVE")
                                .font(ConsoleTheme.data(9, weight: .bold))
                                .foregroundStyle(activeForeground)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(activeAccent)
                                )
                                .padding(7)
                        }
                    }
                    .clipped()

                Rectangle()
                    .fill(isActive ? activeAccent.opacity(0.45) : ConsoleTheme.divider)
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(resolvedTitle)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(ConsoleTheme.white)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(slotCode)
                            .font(ConsoleTheme.data(10, weight: .bold))
                            .foregroundStyle(isActive ? activeAccent : ConsoleTheme.textMuted)
                    }

                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(isActive ? ConsoleTheme.g200 : ConsoleTheme.g100)
            }
            .clipShape(RoundedRectangle(cornerRadius: ConsoleTheme.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ConsoleTheme.radiusCard, style: .continuous)
                    .stroke(isActive ? activeAccent : ConsoleTheme.divider, lineWidth: isActive ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                onRequestRename()
            } label: {
                Label("自定义此效果名称...", systemImage: "pencil")
            }
            if hasCustomTitle {
                Button(role: .destructive) {
                    onResetTitle()
                } label: {
                    Label("恢复默认名称（\(defaultTitle)）", systemImage: "arrow.counterclockwise")
                }
            }
        }
    }
}

struct EffectCategoryFilterBar<Category: Hashable & Identifiable>: View {
    let categories: [Category]
    @Binding var selection: Category
    let accent: Color
    let activeForeground: Color
    let titleProvider: (Category) -> String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(categories) { cat in
                    let selected = (cat == selection)
                    Button {
                        selection = cat
                    } label: {
                        Text(titleProvider(cat))
                            .font(ConsoleTheme.data(11, weight: .bold))
                            .foregroundStyle(selected ? activeForeground : ConsoleTheme.textSecondary)
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .background(
                                RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                                    .fill(selected ? accent : ConsoleTheme.g100)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: ConsoleTheme.radiusControl, style: .continuous)
                                    .stroke(selected ? Color.clear : ConsoleTheme.divider, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - 1. MADRIX Ceiling & Wall Membrane Exact 51-Preset Catalog & Live Matrix Renderer

enum MadrixEffectCategory: String, CaseIterable, Identifiable {
    case all = "全部 (51)"
    case singleWall = "单墙·分区"
    case ambient = "常亮与视频"
    case linear = "线性追光"
    case ripple = "几何涟漪"
    case vortex = "雷达与风车"
    case strobe = "高频矩阵"

    var id: String { rawValue }
}

struct MadrixEffectMeta: Identifiable {
    let slot: Int
    let title: String
    let subtitle: String
    let badge: String
    let category: MadrixEffectCategory

    var id: Int { slot }
    var key: String { "S1P\(slot)" }
}

enum MadrixEffectCatalog {
    static let all: [MadrixEffectMeta] = [
        // Constant-Lit Full Hall & Single-Wall / Single-Zone Presets (top row)
        MadrixEffectMeta(slot: 49,  title: "纯白全亮天幕", subtitle: "天幕+前后墙 RGBW 四芯满亮主照明", badge: "全场全亮", category: .ambient),
        MadrixEffectMeta(slot: 100, title: "全场纯白 W 常亮", subtitle: "天幕+前后墙单开纯白 W 芯片柔和常亮", badge: "纯 W 常亮", category: .ambient),
        MadrixEffectMeta(slot: 91,  title: "前墙单独常亮", subtitle: "仅大屏四周前墙常亮 · 顶棚与后墙全黑", badge: "仅前墙常亮", category: .singleWall),
        MadrixEffectMeta(slot: 71,  title: "后墙单独常亮", subtitle: "仅尾厅整面后墙常亮 · 前墙与顶棚全黑", badge: "仅后墙常亮", category: .singleWall),
        MadrixEffectMeta(slot: 81,  title: "中顶天幕单亮", subtitle: "仅顶部中区天幕常亮 · 前后两面墙全黑", badge: "仅中顶常亮", category: .singleWall),

        // Single-Wall (Rear Wall) Image, NDI & Dynamic Effects
        MadrixEffectMeta(slot: 72,  title: "后墙静态画面", subtitle: "仅尾厅后墙独立静态图案映射", badge: "仅后墙图案", category: .singleWall),
        MadrixEffectMeta(slot: 47,  title: "后墙 NDI 映射", subtitle: "仅尾厅后墙同步大屏 NDI 视频流", badge: "仅后墙 NDI", category: .singleWall),
        MadrixEffectMeta(slot: 74,  title: "后墙 · 圆环涟漪", subtitle: "仅尾厅后墙单面同心圆波扩散", badge: "仅后墙涟漪", category: .singleWall),
        MadrixEffectMeta(slot: 75,  title: "后墙 · 方框涟漪", subtitle: "仅尾厅后墙单面矩形光框扩散", badge: "仅后墙方框", category: .singleWall),
        MadrixEffectMeta(slot: 76,  title: "后墙 · 菱形涟漪", subtitle: "仅尾厅后墙单面菱形光波扩散", badge: "仅后墙菱形", category: .singleWall),
        MadrixEffectMeta(slot: 77,  title: "后墙 · 双翼对冲", subtitle: "仅尾厅后墙左右双源菱形波对冲", badge: "仅后墙对冲", category: .singleWall),
        MadrixEffectMeta(slot: 78,  title: "后墙 · 对称人字波", subtitle: "仅尾厅后墙左右镜像线性三角波", badge: "仅后墙人字", category: .singleWall),
        MadrixEffectMeta(slot: 79,  title: "后墙 · 宽幅螺旋", subtitle: "仅尾厅后墙 80 BPM 宽幅螺旋风车", badge: "仅后墙螺旋", category: .singleWall),
        MadrixEffectMeta(slot: 80,  title: "后墙 · 密纹螺旋", subtitle: "仅尾厅后墙 80 BPM 密纹高频螺旋", badge: "仅后墙密旋", category: .singleWall),

        // Full-Hall NDI Video Mapping & Ambient Breath
        MadrixEffectMeta(slot: 65,  title: "全场 NDI 映射 1", subtitle: "天幕+前后墙全局 NDI 视频流同步 1", badge: "全厅 NDI 1", category: .ambient),
        MadrixEffectMeta(slot: 66,  title: "全场 NDI 映射 2", subtitle: "天幕+前后墙 160×264 原生视频同步 2", badge: "全厅 NDI 2", category: .ambient),
        MadrixEffectMeta(slot: 67,  title: "全场 NDI 映射 3", subtitle: "天幕+前后墙 160×264 原生视频同步 3", badge: "全厅 NDI 3", category: .ambient),
        MadrixEffectMeta(slot: 68,  title: "全场 NDI 映射 4", subtitle: "天幕+前后墙 160×264 原生视频同步 4", badge: "全厅 NDI 4", category: .ambient),
        MadrixEffectMeta(slot: 31,  title: "云层呼吸流光", subtitle: "柔和云雾团块明暗流动", badge: "云层流光", category: .ambient),
        MadrixEffectMeta(slot: 32,  title: "极慢柔波呼吸 A", subtitle: "17.6 BPM 全顶舒缓明暗渐变", badge: "慢速呼吸", category: .ambient),
        MadrixEffectMeta(slot: 33,  title: "极慢柔波呼吸 B", subtitle: "17.6 BPM 全顶交替柔光律动", badge: "慢速律动", category: .ambient),

        MadrixEffectMeta(slot: 5,  title: "纵向光幕横扫", subtitle: "宽幅竖向光带左右往复追光", badge: "左右追光", category: .linear),
        MadrixEffectMeta(slot: 6,  title: "横向光幕纵扫", subtitle: "宽幅横向光带前后往复追光", badge: "前后追光", category: .linear),
        MadrixEffectMeta(slot: 7,  title: "斜向平行流水", subtitle: "右上 45° 对角平行光波推进", badge: "45° 斜扫", category: .linear),
        MadrixEffectMeta(slot: 8,  title: "V 字人字对冲", subtitle: "左右 45° 斜波交汇人字流光", badge: "双向交汇", category: .linear),
        MadrixEffectMeta(slot: 19, title: "纵向三波推进", subtitle: "120 BPM 三道横波向前推进", badge: "120 BPM", category: .linear),
        MadrixEffectMeta(slot: 20, title: "侧翼十字织网", subtitle: "120 BPM 向左+向前正交交织", badge: "十字交织", category: .linear),
        MadrixEffectMeta(slot: 21, title: "左上正交穿梭", subtitle: "宽幅光带向左与向前交错滑行", badge: "正交滑行", category: .linear),
        MadrixEffectMeta(slot: 22, title: "右下正交穿梭", subtitle: "宽幅光带向右与向后交错滑行", badge: "正交滑行", category: .linear),

        MadrixEffectMeta(slot: 1,  title: "菱形波 · 后向前", subtitle: "尾厅向大屏方向菱形扩散", badge: "后→前", category: .ripple),
        MadrixEffectMeta(slot: 2,  title: "菱形波 · 前向后", subtitle: "大屏向尾厅方向菱形扩散", badge: "前→后", category: .ripple),
        MadrixEffectMeta(slot: 9,  title: "中心圆环涟漪", subtitle: "中央同心圆环向外层层扩散", badge: "同心圆波", category: .ripple),
        MadrixEffectMeta(slot: 10, title: "中心方框涟漪", subtitle: "中央矩形光框向外层层扩散", badge: "矩形扩散", category: .ripple),
        MadrixEffectMeta(slot: 11, title: "中心菱形涟漪", subtitle: "中央菱形光框向外层层扩散", badge: "菱形扩散", category: .ripple),
        MadrixEffectMeta(slot: 16, title: "左翼三连菱波", subtitle: "左侧单源三道菱形波横扫", badge: "左翼扩散", category: .ripple),
        MadrixEffectMeta(slot: 17, title: "左右双翼对冲", subtitle: "左右两侧菱形波向中央碰撞", badge: "双翼对冲", category: .ripple),
        MadrixEffectMeta(slot: 18, title: "三源汇聚脉冲", subtitle: "左右菱形对冲 + 中央长波叠加", badge: "三源叠加", category: .ripple),
        MadrixEffectMeta(slot: 30, title: "方菱叠影涟漪", subtitle: "正方形 + 菱形双层八角扩散", badge: "八角几何", category: .ripple),

        MadrixEffectMeta(slot: 3,  title: "双束雷达扫描", subtitle: "对称 2 翼旋转光束环扫天幕", badge: "2 翼雷达", category: .vortex),
        MadrixEffectMeta(slot: 4,  title: "五束星芒雷达", subtitle: "5 翼星形旋转光束环扫天幕", badge: "5 翼星芒", category: .vortex),
        MadrixEffectMeta(slot: 12, title: "单翼正反双雷达", subtitle: "顺逆时针双束雷达交叉扫掠", badge: "正反双扫", category: .vortex),
        MadrixEffectMeta(slot: 13, title: "双翼正反十字旋", subtitle: "顺逆双翼十字光束交错旋转", badge: "十字双旋", category: .vortex),
        MadrixEffectMeta(slot: 14, title: "菱波雷达混叠", subtitle: "中心双重菱形波 + 逆向雷达", badge: "波雷达叠", category: .vortex),
        MadrixEffectMeta(slot: 15, title: "圆波三星雷达", subtitle: "中心双环圆波 + 三翼逆向雷达", badge: "圆波三星", category: .vortex),
        MadrixEffectMeta(slot: 25, title: "双翼双旋风车", subtitle: "2 翼顺逆时针螺旋涡流交织", badge: "2 翼双旋", category: .vortex),
        MadrixEffectMeta(slot: 26, title: "三翼双旋风车", subtitle: "3 翼顺逆时针螺旋涡流交织", badge: "3 翼双旋", category: .vortex),
        MadrixEffectMeta(slot: 27, title: "四翼双旋风车", subtitle: "4 翼顺逆时针螺旋涡流交织", badge: "4 翼双旋", category: .vortex),
        MadrixEffectMeta(slot: 28, title: "五翼双旋风车", subtitle: "5 翼顺逆时针螺旋涡流交织", badge: "5 翼双旋", category: .vortex),
        MadrixEffectMeta(slot: 29, title: "六翼双旋风车", subtitle: "6 翼顺逆时针螺旋涡流交织", badge: "6 翼双旋", category: .vortex),

        MadrixEffectMeta(slot: 23, title: "6×6 方格快闪", subtitle: "150 BPM 分区方格阵列高频律动", badge: "150 BPM", category: .strobe),
        MadrixEffectMeta(slot: 24, title: "6×6 菱格快闪", subtitle: "150 BPM 分区菱形阵列高频律动", badge: "150 BPM", category: .strobe),
    ]

    static func items(in category: MadrixEffectCategory) -> [MadrixEffectMeta] {
        if category == .all { return all }
        return all.filter { $0.category == category }
    }
}

struct MadrixLivePreview: View {
    let slot: Int
    let time: Double
    let tintRGB: (r: Double, g: Double, b: Double)
    let isActive: Bool

    var body: some View {
        Canvas { ctx, size in
            // Deep ceiling cavity backdrop
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.03, green: 0.035, blue: 0.045)))

            let cols = 16
            let rows = 10
            let padX: CGFloat = 3
            let padY: CGFloat = 3
            let gap: CGFloat = 2
            let cellW = (size.width - padX * 2 - CGFloat(cols - 1) * gap) / CGFloat(cols)
            let cellH = (size.height - padY * 2 - CGFloat(rows - 1) * gap) / CGFloat(rows)

            // Ensure preview color is always luminous even if membrane is blacked out
            let isNearBlack = (tintRGB.r + tintRGB.g + tintRGB.b) < 0.15
            let cr = isNearBlack ? 0.90 : tintRGB.r
            let cg = isNearBlack ? 0.95 : tintRGB.g
            let cb = isNearBlack ? 1.00 : tintRGB.b
            let gain = isActive ? 1.0 : 0.86

            for row in 0..<rows {
                let ny = (Double(row) + 0.5) / Double(rows) // 0 = front (screen), 1 = back (rear)
                for col in 0..<cols {
                    let nx = (Double(col) + 0.5) / Double(cols) // 0 = left, 1 = right
                    var v = Self.intensity(slot: slot, x: nx, y: ny, t: time)
                    v = max(0, min(1, v))

                    let x = padX + CGFloat(col) * (cellW + gap)
                    let y = padY + CGFloat(row) * (cellH + gap)
                    let rect = CGRect(x: x, y: y, width: max(1, cellW), height: max(1, cellH))

                    if v <= 0.01 {
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 1.8), with: .color(Color(red: 0.05, green: 0.055, blue: 0.065)))
                    } else if slot == 47 || (65...68).contains(slot) {
                        // NDI Video Mapping: flowing spectrum sync preview
                        let hue = (nx * 0.65 + time * 0.14 + Double(slot % 5) * 0.13 + sin(ny * 4 + time) * 0.08).truncatingRemainder(dividingBy: 1.0)
                        let c = Color(hue: hue < 0 ? hue + 1 : hue, saturation: 0.78, brightness: 0.22 + 0.78 * v * gain)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 1.8), with: .color(c))
                    } else if slot == 72 {
                        // Rear-wall static graphic image preview
                        let c = Color(red: 0.92 * v * gain, green: 0.96 * v * gain, blue: 1.0 * v * gain)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 1.8), with: .color(c))
                    } else {
                        let bkg = 0.06
                        let lum = bkg + (1.0 - bkg) * v * gain
                        let c = Color(red: cr * lum, green: cg * lum, blue: cb * lum)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 1.8), with: .color(c))
                    }
                }
            }
        }
    }

    private static func wave(_ phase: Double, width: Double = 0.45) -> Double {
        let f = phase - floor(phase)
        let d = abs(f - 0.5) * 2.0
        return max(0, 1.0 - d / max(0.08, width))
    }

    private static func radar(dx: Double, dy: Double, blades: Double, angleOffset: Double, sharpness: Double = 0.42) -> Double {
        let ang = atan2(dy, dx) / (2.0 * .pi) + 0.5
        return wave(ang * blades + angleOffset, width: sharpness)
    }

    private static func spiral(dx: Double, dy: Double, arms: Double, twist: Double, t: Double, dir: Double) -> Double {
        let ang = atan2(dy, dx) / (2.0 * .pi) + 0.5
        let r = hypot(dx, dy)
        return wave(ang * arms + r * twist * dir - t * 0.55 * dir, width: 0.46)
    }

    private static func intensity(slot: Int, x: Double, y: Double, t: Double) -> Double {
        let dx = x - 0.5
        let dy = y - 0.5
        let r = hypot(dx, dy)
        let diamond = abs(dx) + abs(dy)
        let square = max(abs(dx), abs(dy))

        switch slot {
        case 49: // SCE Color Pure White RGBW
            return 0.94
        case 100: // SCE Color Pure W-chip only (0,0,0,255)
            return 0.72
        case 91: // Front Stage Wall only (Q1..Q18, top band)
            return (y <= 0.22 && x >= 0.06 && x <= 0.94) ? 0.96 : 0.0
        case 81: // Center Ceiling Canopy only (Z1..Z6, center block)
            return (y >= 0.30 && y <= 0.68 && x >= 0.18 && x <= 0.82) ? 0.96 : 0.0
        case 71: // Rear Elevation Wall only (#32 后, bottom band)
            return (y >= 0.76 && x >= 0.18 && x <= 0.82) ? 0.96 : 0.0
        case 72: // Rear Wall static image
            guard y >= 0.76 && x >= 0.18 && x <= 0.82 else { return 0.0 }
            let ux = (x - 0.18) / 0.64
            return 0.45 + 0.50 * (1.0 - abs(ux - 0.5) * 1.4)
        case 47: // Rear Wall NDI Video Mapping
            guard y >= 0.76 && x >= 0.18 && x <= 0.82 else { return 0.0 }
            return 0.55 + 0.45 * sin(x * 7.0 - t * 2.4 + cos(y * 5.0 + t))
        case 65, 66, 67, 68: // Full-Hall NDI Video Mapping 1..4
            let phase = Double(slot - 65) * 1.1
            return 0.52 + 0.48 * sin(x * 6.5 - t * 2.2 + phase + cos(y * 5.0 + t))
        case 74, 75, 76, 77, 78, 79, 80: // Rear-Wall-Only Dynamic Effects
            guard y >= 0.76 && x >= 0.18 && x <= 0.82 else { return 0.0 }
            let lx = (x - 0.18) / 0.64
            let ly = (y - 0.76) / 0.24
            let ldx = lx - 0.5
            let ldy = ly - 0.5
            switch slot {
            case 74: return wave(hypot(ldx, ldy) * 2.4 - t * 0.95, width: 0.52)
            case 75: return wave(max(abs(ldx), abs(ldy)) * 2.4 - t * 0.95, width: 0.52)
            case 76: return wave((abs(ldx) + abs(ldy)) * 2.2 - t * 0.95, width: 0.52)
            case 77:
                let dL = abs(lx) + abs(ldy)
                let dR = abs(1.0 - lx) + abs(ldy)
                return max(wave(dL * 2.4 - t * 1.0, width: 0.45), wave(dR * 2.4 - t * 1.0, width: 0.45))
            case 78: return wave((abs(ldx) * 2.0 + ly * 0.5) * 1.8 - t * 0.95, width: 0.48)
            case 79: return spiral(dx: ldx, dy: ldy, arms: 2, twist: 1.1, t: t * 0.7, dir: 1)
            default: return spiral(dx: ldx, dy: ldy, arms: 4, twist: 2.6, t: t * 0.7, dir: 1)
            }
        case 31: // SCE Clouds
            let n = sin(x * 5.2 + t * 0.8) * cos(y * 4.5 - t * 0.6)
                + 0.5 * sin((x + y) * 7.5 + t * 1.1)
            return max(0, min(1, 0.48 + 0.45 * n))
        case 32: // Slow breath A (17.6 BPM)
            return 0.25 + 0.75 * (0.5 + 0.5 * sin(t * 0.85))
        case 33: // Slow breath B (17.6 BPM spatial)
            return 0.20 + 0.80 * (0.5 + 0.5 * sin(t * 0.85 + r * 3.2))

        case 5: // Vertical light bar sweeping left <-> right
            let pos = (t * 0.42).truncatingRemainder(dividingBy: 1.3) - 0.15
            return max(0, 1.0 - abs(x - pos) / 0.16)
        case 6: // Horizontal light bar sweeping front <-> back
            let pos = (t * 0.42).truncatingRemainder(dividingBy: 1.3) - 0.15
            return max(0, 1.0 - abs(y - pos) / 0.18)
        case 7: // Diagonal parallel top-right
            return wave((x - y) * 1.6 - t * 0.85, width: 0.42)
        case 8: // Chevron V-collision (top-right + top-left)
            let a = wave((x - y) * 1.5 - t * 0.85, width: 0.38)
            let b = wave((-x - y) * 1.5 - t * 0.85, width: 0.38)
            return max(a, b)
        case 19: // 3 linear bands moving up
            return wave(y * 3.0 + t * 0.95, width: 0.42)
        case 20: // Left + Up orthogonal weave
            let a = wave(x * 2.2 + t * 0.85, width: 0.36)
            let b = wave(y * 2.5 + t * 0.95, width: 0.36)
            return max(a, b)
        case 21: // Wide Left + Up
            return max(wave(x * 1.4 + t * 0.75, width: 0.36), wave(y * 1.4 + t * 0.75, width: 0.36))
        case 22: // Wide Right + Down
            return max(wave(x * 1.4 - t * 0.75, width: 0.36), wave(y * 1.4 - t * 0.75, width: 0.36))

        case 1: // Diamond back -> front (center 50,100)
            let d = abs(x - 0.5) + abs(y - 1.0)
            return wave(d * 1.35 - t * 0.85, width: 0.52)
        case 2: // Diamond front -> back (center 50,0)
            let d = abs(x - 0.5) + abs(y - 0.0)
            return wave(d * 1.35 - t * 0.85, width: 0.52)
        case 9: // Center circle ripple
            return wave(r * 2.8 - t * 0.95, width: 0.50)
        case 10: // Center square ripple
            return wave(square * 2.8 - t * 0.95, width: 0.50)
        case 11: // Center diamond ripple
            return wave(diamond * 2.2 - t * 0.95, width: 0.50)
        case 16: // Left-edge 3-crest diamond wave (center 0,50)
            let d = abs(x) + abs(y - 0.5)
            return wave(d * 2.6 - t * 1.0, width: 0.42)
        case 17: // Dual-wing diamond collision (0,50 + 100,50)
            let dL = abs(x) + abs(y - 0.5)
            let dR = abs(1.0 - x) + abs(y - 0.5)
            return max(wave(dL * 2.6 - t * 1.0, width: 0.40), wave(dR * 2.6 - t * 1.0, width: 0.40))
        case 18: // Triple source (left + right + center)
            let dL = abs(x) + abs(y - 0.5)
            let dR = abs(1.0 - x) + abs(y - 0.5)
            return max(max(wave(dL * 2.4 - t * 1.0, width: 0.35), wave(dR * 2.4 - t * 1.0, width: 0.35)), wave(r * 1.5 - t * 0.75, width: 0.38))
        case 30: // Diamond + Square octagram ripple
            return max(wave(diamond * 1.8 - t * 0.85, width: 0.40), wave(square * 2.2 - t * 0.85, width: 0.40))

        case 3: // 2-blade radar
            return radar(dx: dx, dy: dy, blades: 2, angleOffset: -t * 0.42, sharpness: 0.48)
        case 4: // 5-blade radar
            return radar(dx: dx, dy: dy, blades: 5, angleOffset: -t * 0.42, sharpness: 0.48)
        case 12: // Counter-rotating 1+1 radar
            return max(radar(dx: dx, dy: dy, blades: 1, angleOffset: -t * 0.55, sharpness: 0.34),
                       radar(dx: dx, dy: dy, blades: 1, angleOffset:  t * 0.55, sharpness: 0.34))
        case 13: // Counter-rotating 2+2 cross radar
            return max(radar(dx: dx, dy: dy, blades: 2, angleOffset: -t * 0.52, sharpness: 0.34),
                       radar(dx: dx, dy: dy, blades: 2, angleOffset:  t * 0.52, sharpness: 0.34))
        case 14: // Diamond + counter radar
            return max(wave(diamond * 2.4 - t * 0.9, width: 0.36),
                       radar(dx: dx, dy: dy, blades: 1, angleOffset: t * 0.52, sharpness: 0.36))
        case 15: // Circle + 3-blade radar
            return max(wave(r * 2.4 - t * 0.9, width: 0.40),
                       radar(dx: dx, dy: dy, blades: 3, angleOffset: t * 0.48, sharpness: 0.34))
        case 25: // 2-arm counter-rotating spiral
            return max(spiral(dx: dx, dy: dy, arms: 2, twist: 1.5, t: t, dir: 1),
                       spiral(dx: dx, dy: dy, arms: 2, twist: 1.5, t: t, dir: -1))
        case 26: // 3-arm counter-rotating spiral
            return max(spiral(dx: dx, dy: dy, arms: 3, twist: 1.5, t: t, dir: 1),
                       spiral(dx: dx, dy: dy, arms: 3, twist: 1.5, t: t, dir: -1))
        case 27: // 4-arm counter-rotating spiral
            return max(spiral(dx: dx, dy: dy, arms: 4, twist: 1.6, t: t, dir: 1),
                       spiral(dx: dx, dy: dy, arms: 4, twist: 1.6, t: t, dir: -1))
        case 28: // 5-arm counter-rotating spiral
            return max(spiral(dx: dx, dy: dy, arms: 5, twist: 1.6, t: t, dir: 1),
                       spiral(dx: dx, dy: dy, arms: 5, twist: 1.6, t: t, dir: -1))
        case 29: // 6-arm counter-rotating spiral
            return max(spiral(dx: dx, dy: dy, arms: 6, twist: 1.6, t: t, dir: 1),
                       spiral(dx: dx, dy: dy, arms: 6, twist: 1.6, t: t, dir: -1))

        case 23: // 6x6 tiled square 150 BPM
            let tx = (x * 4.0).truncatingRemainder(dividingBy: 1.0) - 0.5
            let ty = (y * 3.0).truncatingRemainder(dividingBy: 1.0) - 0.5
            return wave(max(abs(tx), abs(ty)) * 2.8 - t * 1.65, width: 0.52)
        case 24: // 6x6 tiled diamond 150 BPM
            let tx = (x * 4.0).truncatingRemainder(dividingBy: 1.0) - 0.5
            let ty = (y * 3.0).truncatingRemainder(dividingBy: 1.0) - 0.5
            return wave((abs(tx) + abs(ty)) * 2.2 - t * 1.65, width: 0.52)

        default:
            return wave(r * 2.5 - t * 0.9, width: 0.45)
        }
    }
}

// MARK: - 2. Resolume Arena Panoramic Catalog, Smart Alpha-Cropping & Live Chaser Preview

enum ArenaClipCategory: String, CaseIterable, Identifiable {
    case all = "全部 (37)"
    case chaser = "灯带追光"
    case brand = "品牌阵列"
    case spatial = "立体空间"
    case louver = "百叶与线条"
    case fluid = "水银与声波"

    var id: String { rawValue }
}

struct ArenaClipMeta: Identifiable {
    let layer: Int
    let clip: Int
    let title: String
    let subtitle: String
    let badge: String
    let category: ArenaClipCategory

    var id: String { "L\(layer):C\(clip)" }
    var key: String { id }
}

enum ArenaEffectCatalog {
    static let layer1: [ArenaClipMeta] = [
        ArenaClipMeta(layer: 1, clip: 1,  title: "追光灯带 · 残影流光", subtitle: "多段残影拖尾横向追逐", badge: "Chaser 追光", category: .chaser),
        ArenaClipMeta(layer: 1, clip: 2,  title: "追光灯带 · 极速单束", subtitle: "窄束高速横向穿梭扫掠", badge: "Chaser 追光", category: .chaser),
        ArenaClipMeta(layer: 1, clip: 3,  title: "追光灯带 · 宽幅推进", subtitle: "宽幅长持留渐变推进", badge: "Chaser 追光", category: .chaser),
        ArenaClipMeta(layer: 1, clip: 4,  title: "追光灯带 · 脉冲律动", subtitle: "分段交替呼吸脉冲闪烁", badge: "Chaser 追光", category: .chaser),

        ArenaClipMeta(layer: 1, clip: 5,  title: "品牌阵列 · 白光扫掠", subtitle: "UMX 矩阵斜向白光流影", badge: "18:1 品牌", category: .brand),
        ArenaClipMeta(layer: 1, clip: 6,  title: "品牌阵列 · 星火粒子", subtitle: "UMX 矩阵赤红粒子飞散", badge: "18:1 品牌", category: .brand),
        ArenaClipMeta(layer: 1, clip: 7,  title: "品牌阵列 · 暗银金属", subtitle: "UMX 矩阵金属冷光质感", badge: "18:1 品牌", category: .brand),
        ArenaClipMeta(layer: 1, clip: 8,  title: "品牌阵列 · 极简流线 A", subtitle: "UMX 极简白光描边律动", badge: "18:1 品牌", category: .brand),
        ArenaClipMeta(layer: 1, clip: 9,  title: "品牌阵列 · 极简流线 B", subtitle: "UMX 纤细水平光轨闪动", badge: "18:1 品牌", category: .brand),
        ArenaClipMeta(layer: 1, clip: 10, title: "品牌阵列 · 分段展开", subtitle: "UMX 标识自左向右递进", badge: "18:1 品牌", category: .brand),
        ArenaClipMeta(layer: 1, clip: 11, title: "品牌阵列 · 全幅常亮", subtitle: "UMX 满屏高对比阵列展示", badge: "18:1 品牌", category: .brand),

        ArenaClipMeta(layer: 1, clip: 12, title: "空间网格 · 径向透视", subtitle: "3D 极简建筑网格径向旋转", badge: "60FPS 3D", category: .spatial),
        ArenaClipMeta(layer: 1, clip: 13, title: "立体方砖 · 纵深脉冲", subtitle: "3D 浮雕方砖前后起伏律动", badge: "60FPS 3D", category: .spatial),
        ArenaClipMeta(layer: 1, clip: 14, title: "立体方砖 · 悬浮阵列", subtitle: "3D 建筑方砖慢速空间呼吸", badge: "60FPS 3D", category: .spatial),
        ArenaClipMeta(layer: 1, clip: 15, title: "立体方砖 · 单向翻转", subtitle: "3D 矩阵方砖连贯旋动", badge: "60FPS 3D", category: .spatial),
        ArenaClipMeta(layer: 1, clip: 16, title: "立体方砖 · 双轴旋动", subtitle: "3D 矩阵方砖多维立体翻转", badge: "60FPS 3D", category: .spatial),
        ArenaClipMeta(layer: 1, clip: 17, title: "巨幕光影 · 宽幅转折 A", subtitle: "60fps 建筑巨幕光影扫掠", badge: "60FPS 全景", category: .spatial),
        ArenaClipMeta(layer: 1, clip: 18, title: "巨幕光影 · 宽幅转折 B", subtitle: "60fps 高反差折面光影", badge: "60FPS 全景", category: .spatial),

        ArenaClipMeta(layer: 1, clip: 19, title: "机械百叶 · 宽格律动 01", subtitle: "竖向百叶折板波浪翻转 A", badge: "60FPS 百叶", category: .louver),
        ArenaClipMeta(layer: 1, clip: 20, title: "机械百叶 · 宽格律动 02", subtitle: "竖向百叶折板波浪翻转 B", badge: "60FPS 百叶", category: .louver),
        ArenaClipMeta(layer: 1, clip: 21, title: "机械百叶 · 宽格律动 03", subtitle: "竖向百叶折板波浪翻转 C", badge: "60FPS 百叶", category: .louver),
        ArenaClipMeta(layer: 1, clip: 22, title: "机械百叶 · 宽格律动 04", subtitle: "竖向百叶折板交错推进", badge: "60FPS 百叶", category: .louver),
        ArenaClipMeta(layer: 1, clip: 23, title: "机械百叶 · 宽格律动 05", subtitle: "竖向百叶长周期全景律动", badge: "60FPS 百叶", category: .louver),
        ArenaClipMeta(layer: 1, clip: 24, title: "全景丝线 · 赤红交织", subtitle: "红色几何光线全幅交错穿梭", badge: "赤红线条", category: .louver),
        ArenaClipMeta(layer: 1, clip: 25, title: "全景丝线 · 冰青交织", subtitle: "青色几何光线全幅交错穿梭", badge: "冰青线条", category: .louver),
        ArenaClipMeta(layer: 1, clip: 26, title: "全景丝线 · 银蓝微光", subtitle: "冰蓝极细光丝柔缓浮动", badge: "银蓝微光", category: .louver),

        ArenaClipMeta(layer: 1, clip: 27, title: "液态水银 · 金属涌动 01", subtitle: "3D 液态铬金属波浪翻涌 A", badge: "液态金属", category: .fluid),
        ArenaClipMeta(layer: 1, clip: 28, title: "液态水银 · 金属涌动 02", subtitle: "3D 液态铬金属波浪翻涌 B", badge: "液态金属", category: .fluid),
        ArenaClipMeta(layer: 1, clip: 29, title: "液态水银 · 金属涌动 03", subtitle: "3D 液态铬金属高光起伏", badge: "液态金属", category: .fluid),
        ArenaClipMeta(layer: 1, clip: 30, title: "液态水银 · 金属涌动 04", subtitle: "3D 液态铬金属澎湃浪峰", badge: "液态金属", category: .fluid),
        ArenaClipMeta(layer: 1, clip: 31, title: "电光声波 · 翡翠青脉 01", subtitle: "赛博青绿声波网格律动 A", badge: "声波网格", category: .fluid),
        ArenaClipMeta(layer: 1, clip: 32, title: "电光声波 · 翡翠青脉 02", subtitle: "赛博青绿声波网格律动 B", badge: "声波网格", category: .fluid),
        ArenaClipMeta(layer: 1, clip: 33, title: "电光声波 · 翡翠青脉 03", subtitle: "赛博青绿声波网格律动 C", badge: "声波网格", category: .fluid),
        ArenaClipMeta(layer: 1, clip: 34, title: "电光声波 · 暗红脉冲", subtitle: "赛博绯红声波网格起伏", badge: "暗红声波", category: .fluid),
        ArenaClipMeta(layer: 1, clip: 35, title: "深海潮汐 · 海岸浪涌", subtitle: "超宽幅实景海浪拍岸涌动", badge: "实景海浪", category: .fluid),
        ArenaClipMeta(layer: 1, clip: 36, title: "赛博粒子 · 镜像波阵 A", subtitle: "对称点阵粒子波纹扩散", badge: "粒子矩阵", category: .fluid),
        ArenaClipMeta(layer: 1, clip: 37, title: "赛博粒子 · 镜像波阵 B", subtitle: "对称点阵粒子呼吸循环", badge: "粒子矩阵", category: .fluid),
    ]

    static let layer2: [ArenaClipMeta] = [
        ArenaClipMeta(layer: 2, clip: 1, title: "UMX 图腾 · 双重遮罩追光", subtitle: "前景透明叠层 · 遮罩残影扫掠", badge: "L2 叠层", category: .brand),
        ArenaClipMeta(layer: 2, clip: 2, title: "UMX 标徽 · 极速切片流光", subtitle: "前景透明叠层 · 快速追光闪烁", badge: "L2 叠层", category: .brand),
        ArenaClipMeta(layer: 2, clip: 3, title: "UMX 标徽 · 宽幅呼吸展开", subtitle: "前景透明叠层 · 长持留柔光", badge: "L2 叠层", category: .brand),
        ArenaClipMeta(layer: 2, clip: 4, title: "UMX 标徽 · 节拍交替律动", subtitle: "前景透明叠层 · 分区律动", badge: "L2 叠层", category: .brand),
    ]

    static func layer1Items(in category: ArenaClipCategory) -> [ArenaClipMeta] {
        if category == .all { return layer1 }
        return layer1.filter { $0.category == category }
    }
}

final class ArenaSmartThumbCache {
    static let shared = ArenaSmartThumbCache()
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 120
    }

    func processedImage(forKey key: String, rawImage: UIImage?) -> UIImage? {
        guard let rawImage, let cg = rawImage.cgImage else { return nil }
        let cacheKey = "\(key)_\(cg.width)x\(cg.height)" as NSString
        if let hit = cache.object(forKey: cacheKey) {
            return hit
        }
        guard let out = Self.autoCropAndEnhance(cgImage: cg) else { return nil }
        cache.setObject(out, forKey: cacheKey)
        return out
    }

    /// Trims transparent letterbox bands from Arena 320x240 thumbnails and lifts black-on-alpha stencils (L2 UMX logos)
    private static func autoCropAndEnhance(cgImage: CGImage) -> UIImage? {
        let w = cgImage.width
        let h = cgImage.height
        guard w > 4, h > 4 else { return nil }

        let bytesPerRow = w * 4
        var buf = [UInt8](repeating: 0, count: bytesPerRow * h)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &buf,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))

        var minX = w, maxX = -1, minY = h, maxY = -1
        var opaquePixels = 0
        var lumSum = 0.0

        for y in 0..<h {
            let rowOff = y * bytesPerRow
            for x in 0..<w {
                let off = rowOff + x * 4
                let r = Int(buf[off])
                let g = Int(buf[off + 1])
                let b = Int(buf[off + 2])
                let a = Int(buf[off + 3])
                if a > 18 {
                    opaquePixels += 1
                    lumSum += Double(max(r, max(g, b))) / 255.0
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
            }
        }

        // Blank frame (e.g. L1:C37 loop-07)
        if opaquePixels < 24 || maxX < minX || maxY < minY {
            return nil
        }

        let avgLum = lumSum / Double(max(1, opaquePixels))
        // Lift dark-on-transparent stencil PNGs (e.g. L2 UMX.png / 2_画板 1.png) so they shine on dark cards
        if avgLum < 0.12 && opaquePixels < (w * h * 6 / 10) {
            for i in stride(from: 0, to: buf.count, by: 4) {
                let a = buf[i + 3]
                if a > 12 {
                    let bright = max(buf[i], max(buf[i + 1], buf[i + 2]))
                    if bright < 60 {
                        let lifted = UInt8(min(255, Int(a) * 242 / 255))
                        buf[i] = lifted
                        buf[i + 1] = UInt8(min(255, Int(a) * 246 / 255))
                        buf[i + 2] = UInt8(min(255, Int(a) * 255 / 255))
                    }
                }
            }
        }

        // Re-create CGImage from buffer (possibly lifted) and crop to active content band
        guard let enhanced = ctx.makeImage() else { return nil }

        let contentW = maxX - minX + 1
        let contentH = maxY - minY + 1
        let padY = max(4, contentH / 8)
        let padX = max(2, contentW / 32)
        var cropY = max(0, minY - padY)
        var cropBottom = min(h - 1, maxY + padY)
        // Prevent ultra-thin 10px ribbon strips from zooming to blurry mush: keep at least 36px height
        if (cropBottom - cropY + 1) < 36 {
            let centerY = (minY + maxY) / 2
            cropY = max(0, centerY - 18)
            cropBottom = min(h - 1, cropY + 35)
        }
        let cropX = max(0, minX - padX)
        let cropRight = min(w - 1, maxX + padX)
        let cropRect = CGRect(x: cropX, y: cropY, width: max(1, cropRight - cropX + 1), height: max(1, cropBottom - cropY + 1))

        guard let cropped = enhanced.cropping(to: cropRect) else {
            return UIImage(cgImage: enhanced)
        }
        return UIImage(cgImage: cropped)
    }
}

struct ArenaLivePreview: View {
    let meta: ArenaClipMeta
    let rawImage: UIImage?
    let time: Double
    let tintRGB: [Int]?
    let isActive: Bool

    private var tintColor: Color? {
        guard let rgb = tintRGB, rgb.count == 3 else { return nil }
        return Color(red: Double(rgb[0]) / 255.0, green: Double(rgb[1]) / 255.0, blue: Double(rgb[2]) / 255.0)
    }

    var body: some View {
        let processed = ArenaSmartThumbCache.shared.processedImage(forKey: meta.key, rawImage: rawImage)
        let isChaserL1 = (meta.layer == 1 && (1...4).contains(meta.clip))
        let isSparseProcedural = (meta.layer == 1 && (meta.clip == 37 || (8...10).contains(meta.clip)))

        ZStack {
            Color(red: 0.03, green: 0.03, blue: 0.045)

            if isChaserL1 {
                arenaChaserCanvas(variant: meta.clip)
            } else if let processed, !isSparseProcedural {
                GeometryReader { geo in
                    Image(uiImage: processed)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
                .colorMultiply(tintColor ?? .white)

                // Subtle animated scan shimmer on L2 Chaser overlays & active clips
                if meta.layer == 2 {
                    l2ChaserOverlayCanvas(variant: meta.clip)
                } else if isActive {
                    activeScanShimmer
                }
            } else {
                // Procedural animated fallback for sparse/blank frame-0 clips (L1:C8..10, C37, or offline L2)
                proceduralFallbackCanvas
            }
        }
    }

    private func arenaChaserCanvas(variant: Int) -> some View {
        Canvas { ctx, size in
            let slices = 14
            let gap: CGFloat = 2
            let w = (size.width - CGFloat(slices - 1) * gap) / CGFloat(slices)
            let base = tintColor ?? Color(red: 0.92, green: 0.95, blue: 1.0)

            for i in 0..<slices {
                let u = Double(i) / Double(slices)
                let v: Double
                switch variant {
                case 1: // Echoes trail
                    let head = (time * 0.55).truncatingRemainder(dividingBy: 1.0)
                    var d = head - u
                    if d < 0 { d += 1.0 }
                    v = d < 0.42 ? pow(1.0 - d / 0.42, 1.8) : 0.04
                case 2: // Fast narrow beam
                    let head = (time * 1.15).truncatingRemainder(dividingBy: 1.0)
                    let d = min(abs(head - u), 1.0 - abs(head - u))
                    v = d < 0.12 ? (1.0 - d / 0.12) : 0.04
                case 3: // Wide sustain sweep
                    let head = (time * 0.42).truncatingRemainder(dividingBy: 1.0)
                    var d = head - u
                    if d < 0 { d += 1.0 }
                    v = d < 0.58 ? (1.0 - d / 0.68) : 0.06
                default: // Alternating pulse
                    let phase = sin(time * 3.8 + Double(i % 2) * .pi)
                    v = 0.08 + 0.92 * max(0, phase)
                }
                let rect = CGRect(x: CGFloat(i) * (w + gap), y: 0, width: max(1, w), height: size.height)
                ctx.fill(Path(rect), with: .color(base.opacity(0.08 + 0.88 * v)))
            }
        }
    }

    private func l2ChaserOverlayCanvas(variant: Int) -> some View {
        Canvas { ctx, size in
            let speed = variant == 2 ? 0.95 : (variant == 1 ? 0.52 : 0.65)
            let pos = CGFloat((time * speed).truncatingRemainder(dividingBy: 1.4) - 0.2) * size.width
            let bandW = size.width * (variant == 3 ? 0.42 : 0.24)
            let rect = CGRect(x: pos - bandW * 0.5, y: 0, width: bandW, height: size.height)
            let accent = tintColor ?? (variant == 1 ? ConsoleTheme.neonGreen : ConsoleTheme.neonPurple)
            let grad = Gradient(colors: [.clear, accent.opacity(0.32), .clear])
            ctx.fill(Path(rect), with: .linearGradient(grad, startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)))
        }
    }

    private var activeScanShimmer: some View {
        Canvas { ctx, size in
            let pos = CGFloat((time * 0.45).truncatingRemainder(dividingBy: 1.4) - 0.2) * size.width
            let rect = CGRect(x: pos - 26, y: 0, width: 52, height: size.height)
            let grad = Gradient(colors: [.clear, Color.white.opacity(0.14), .clear])
            ctx.fill(Path(rect), with: .linearGradient(grad, startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)))
        }
    }

    private var proceduralFallbackCanvas: some View {
        Canvas { ctx, size in
            let accent = tintColor ?? (meta.layer == 2 ? ConsoleTheme.neonGreen : Color.white)
            if meta.clip == 37 {
                // Symmetric cyber particle wave (loop-07)
                let cols = 28
                let rows = 8
                for c in 0..<cols {
                    let nx = Double(c) / Double(cols - 1)
                    let symX = abs(nx - 0.5) * 2.0
                    for r in 0..<rows {
                        let ny = Double(r) / Double(rows - 1)
                        let wv = 0.5 + 0.5 * sin(symX * 8.0 - time * 2.8 + ny * 2.4)
                        let pt = CGPoint(x: CGFloat(nx) * size.width, y: CGFloat(ny) * size.height)
                        let rad = CGFloat(1.0 + wv * 1.8)
                        ctx.fill(Path(ellipseIn: CGRect(x: pt.x - rad, y: pt.y - rad, width: rad * 2, height: rad * 2)),
                                 with: .color(accent.opacity(0.15 + 0.80 * wv)))
                    }
                }
            } else {
                // Brand ribbon line shimmer (L1:C8..10 or offline L2)
                let segs = 9
                let segW = size.width / CGFloat(segs)
                let sweep = (time * 0.65).truncatingRemainder(dividingBy: 1.0)
                for i in 0..<segs {
                    let u = Double(i) / Double(segs)
                    let d = min(abs(u - sweep), 1.0 - abs(u - sweep))
                    let glow = max(0.18, 1.0 - d * 3.2)
                    let cx = CGFloat(i) * segW + segW * 0.5
                    let cy = size.height * 0.5
                    let hBar = CGRect(x: cx - segW * 0.34, y: cy - 2, width: segW * 0.68, height: 4)
                    ctx.fill(Path(roundedRect: hBar, cornerRadius: 2), with: .color(accent.opacity(glow)))
                }
            }
        }
    }
}

// MARK: - 3. Laser Volumetric Beam Dynamic Previews (8 FX + 20 Formations)

struct LaserFXMeta: Identifiable {
    let idx: Int
    let title: String
    let subtitle: String
    let badge: String
    var id: Int { idx }
}

enum LaserEffectCatalog {
    static let dynamicFX: [LaserFXMeta] = [
        LaserFXMeta(idx: 20, title: "扇面开合 · 模式 A", subtitle: "双翼激光光幕呼吸张合扫掠", badge: "扇面开合"),
        LaserFXMeta(idx: 21, title: "扇面开合 · 模式 B", subtitle: "交叉折扇光束对向穿插开合", badge: "交叉开合"),
        LaserFXMeta(idx: 22, title: "穹顶旋转 · 慢速", subtitle: "全阵列激光锥面慢速环绕巡航", badge: "慢速旋转"),
        LaserFXMeta(idx: 23, title: "穹顶旋转 · 快速", subtitle: "全阵列激光锥面高速涡旋风暴", badge: "高速旋转"),
        LaserFXMeta(idx: 24, title: "光束律动 · 渐明呼吸", subtitle: "全阵列柔和明暗波浪起伏", badge: "呼吸律动"),
        LaserFXMeta(idx: 25, title: "光束律动 · 序列流光", subtitle: "4 轨激光束依次追逐递进", badge: "序列追逐"),
        LaserFXMeta(idx: 26, title: "光束律动 · 分组跳变", subtitle: "奇偶轨道节拍感交替闪烁", badge: "交替跳变"),
        LaserFXMeta(idx: 27, title: "光束律动 · 高频爆闪", subtitle: "演出高潮快节奏频闪冲击", badge: "高频爆闪"),
    ]
}

struct LaserLivePreview: View {
    enum Mode {
        case dynamicFX(Int)      // idx 20..27
        case formation(Int)      // 0..19
    }

    let mode: Mode
    let time: Double
    let laserRGB: (r: Double, g: Double, b: Double)
    let isActive: Bool

    var body: some View {
        Canvas { ctx, size in
            // Dark atmospheric haze background
            let bgGrad = Gradient(colors: [
                Color(red: 0.03, green: 0.035, blue: 0.05),
                Color(red: 0.015, green: 0.018, blue: 0.025)
            ])
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(bgGrad, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height))
            )

            let isBlack = (laserRGB.r + laserRGB.g + laserRGB.b) < 0.12
            let beamColor = isBlack
                ? Color(red: 0.855, green: 0.988, blue: 0.031)
                : Color(red: laserRGB.r, green: laserRGB.g, blue: laserRGB.b)
            let masterAlpha: Double = isBlack ? 0.35 : (isActive ? 1.0 : 0.78)

            func drawBeam(from p0: CGPoint, to p1: CGPoint, alpha: Double, width: CGFloat = 1.6) {
                guard alpha > 0.03 else { return }
                var path = Path()
                path.move(to: p0)
                path.addLine(to: p1)
                ctx.stroke(path, with: .color(beamColor.opacity(alpha * 0.28 * masterAlpha)), lineWidth: width * 4.2)
                ctx.stroke(path, with: .color(beamColor.opacity(alpha * 0.72 * masterAlpha)), lineWidth: width * 1.9)
                ctx.stroke(path, with: .color(Color.white.opacity(alpha * 0.92 * masterAlpha)), lineWidth: max(0.8, width * 0.65))
            }

            switch mode {
            case .dynamicFX(let idx):
                switch idx {
                case 20: // Fan Open/Close A
                    let spread = 0.14 + 0.36 * (0.5 + 0.5 * sin(time * 2.2))
                    let origin = CGPoint(x: size.width * 0.5, y: 4)
                    for i in -3...3 {
                        let frac = Double(i) / 3.0
                        let endX = size.width * (0.5 + frac * spread)
                        drawBeam(from: origin, to: CGPoint(x: endX, y: size.height), alpha: 0.95)
                    }
                case 21: // Cross Scissor Fan B
                    let swing = 0.28 * sin(time * 2.5)
                    let leftO = CGPoint(x: size.width * 0.22, y: 4)
                    let rightO = CGPoint(x: size.width * 0.78, y: 4)
                    for i in 0..<4 {
                        let f = Double(i) / 3.0 - 0.5
                        drawBeam(from: leftO, to: CGPoint(x: size.width * (0.58 + f * 0.36 + swing), y: size.height), alpha: 0.88)
                        drawBeam(from: rightO, to: CGPoint(x: size.width * (0.42 + f * 0.36 - swing), y: size.height), alpha: 0.88)
                    }
                case 22, 23: // Rotate Slow / Fast (3D Laser Tunnel Cone)
                    let speed = (idx == 23) ? 3.8 : 1.15
                    let origin = CGPoint(x: size.width * 0.5, y: 4)
                    let rx = size.width * 0.38
                    let ry = size.height * 0.16
                    let cy = size.height * 0.86
                    let rays = 10
                    for i in 0..<rays {
                        let a = Double(i) * (2.0 * .pi / Double(rays)) + time * speed
                        let ex = size.width * 0.5 + CGFloat(cos(a)) * rx
                        let ey = cy + CGFloat(sin(a)) * ry
                        let depthAlpha = 0.45 + 0.55 * (0.5 + 0.5 * sin(a))
                        drawBeam(from: origin, to: CGPoint(x: ex, y: ey), alpha: depthAlpha, width: 1.4)
                    }
                case 24: // Dimmer Wave Breath
                    let count = 8
                    for i in 0..<count {
                        let u = (Double(i) + 0.5) / Double(count)
                        let a = 0.18 + 0.82 * (0.5 + 0.5 * sin(time * 2.6 - u * 4.5))
                        let x = CGFloat(u) * size.width
                        drawBeam(from: CGPoint(x: x, y: 4), to: CGPoint(x: x + CGFloat((u - 0.5) * 26), y: size.height), alpha: a)
                    }
                case 25: // Sequential Chase
                    let count = 8
                    let head = (time * 1.4).truncatingRemainder(dividingBy: 1.0)
                    for i in 0..<count {
                        let u = Double(i) / Double(count)
                        var d = head - u
                        if d < 0 { d += 1.0 }
                        let a = d < 0.38 ? pow(1.0 - d / 0.38, 1.5) : 0.08
                        let x = CGFloat((Double(i) + 0.5) / Double(count)) * size.width
                        drawBeam(from: CGPoint(x: x, y: 4), to: CGPoint(x: x, y: size.height), alpha: a)
                    }
                case 26: // Odd/Even Alternate
                    let step = Int(floor(time * 3.2)) % 2
                    for i in 0..<8 {
                        let on = (i % 2 == step)
                        let x = CGFloat((Double(i) + 0.5) / 8.0) * size.width
                        drawBeam(from: CGPoint(x: x, y: 4), to: CGPoint(x: x, y: size.height), alpha: on ? 0.96 : 0.10)
                    }
                default: // 27 High-Freq Strobe
                    let flash = sin(time * 18.0) > -0.15
                    let a = flash ? 1.0 : 0.10
                    for i in 0..<7 {
                        let u = (Double(i) + 0.5) / 7.0
                        let x = CGFloat(u) * size.width
                        drawBeam(from: CGPoint(x: x, y: 4), to: CGPoint(x: size.width * 0.5 + CGFloat(u - 0.5) * size.width * 1.15, y: size.height), alpha: a)
                    }
                }

            case .formation(let idx):
                // 4 ceiling recessed laser tracks with distinct geometric formation pattern per preset 0..19
                let tracks = 4
                let patternType = idx % 5
                let phaseShift = Double(idx) * 0.55
                let sway = sin(time * (1.2 + Double(idx % 4) * 0.35) + phaseShift)

                // Draw subtle ceiling track rails
                for tIdx in 0..<tracks {
                    let tx = size.width * CGFloat(0.14 + Double(tIdx) * 0.24)
                    let rail = CGRect(x: tx - 8, y: 2, width: 16, height: 3)
                    ctx.fill(Path(roundedRect: rail, cornerRadius: 1.5), with: .color(Color.white.opacity(0.18)))
                }

                for tIdx in 0..<tracks {
                    let ox = size.width * CGFloat(0.14 + Double(tIdx) * 0.24)
                    let origin = CGPoint(x: ox, y: 5)
                    let normTrack = Double(tIdx) / 3.0 - 0.5 // -0.5 .. +0.5
                    let targetX: CGFloat
                    let alpha: Double
                    switch patternType {
                    case 0: // Converging center pyramid
                        targetX = size.width * CGFloat(0.5 + normTrack * (0.28 + 0.18 * sway))
                        alpha = 0.75 + 0.25 * (0.5 + 0.5 * sin(time * 2.0 + Double(tIdx)))
                    case 1: // Parallel rhythmic curtain
                        targetX = ox + CGFloat(sway * 18)
                        alpha = 0.55 + 0.45 * (0.5 + 0.5 * sin(time * 2.4 - Double(tIdx) * 1.1))
                    case 2: // X-Cross beams
                        targetX = size.width - ox + CGFloat(sway * 14)
                        alpha = 0.85
                    case 3: // Outward fan wings
                        targetX = size.width * CGFloat(0.5 + normTrack * (1.25 + 0.22 * sway))
                        alpha = 0.82
                    default: // Staggered wave beams
                        targetX = ox + CGFloat(sin(time * 2.2 + Double(tIdx) * 1.4) * 26)
                        alpha = 0.45 + 0.55 * (0.5 + 0.5 * cos(time * 2.8 + Double(tIdx) * 1.5))
                    }
                    drawBeam(from: origin, to: CGPoint(x: targetX, y: size.height), alpha: alpha, width: 1.5)
                }
            }
        }
    }
}

// MARK: - 4. Downlight / Spotlight Optical & Preset Live Previews

struct SpotlightLivePreview: View {
    enum Mode {
        case allWhite
        case zoomWide
        case zoomNarrow
        case airVentWarm
        case preset(Int) // 0..9 (Cue 25..34)
    }

    let mode: Mode
    let time: Double
    let spotRGB: (r: Double, g: Double, b: Double)
    let isZoomWide: Bool
    let isZoomNarrow: Bool
    let isActive: Bool

    var body: some View {
        Canvas { ctx, size in
            // Dark architectural gallery background
            let bgGrad = Gradient(colors: [
                Color(red: 0.04, green: 0.042, blue: 0.052),
                Color(red: 0.018, green: 0.02, blue: 0.025)
            ])
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(bgGrad, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height))
            )

            let floorY = size.height * 0.84
            var floorLine = Path()
            floorLine.move(to: CGPoint(x: 0, y: floorY))
            floorLine.addLine(to: CGPoint(x: size.width, y: floorY))
            ctx.stroke(floorLine, with: .color(Color.white.opacity(0.08)), lineWidth: 1)

            let isBlack = (spotRGB.r + spotRGB.g + spotRGB.b) < 0.12
            let warmWhite = Color(red: 1.0, green: 0.96, blue: 0.88)
            let liveColor = isBlack ? warmWhite : Color(red: spotRGB.r, green: spotRGB.g, blue: spotRGB.b)
            let masterAlpha: Double = isActive ? 1.0 : 0.78

            func drawCone(centerX: CGFloat, halfSpread: CGFloat, color: Color, intensity: Double) {
                guard intensity > 0.02 else { return }
                let topY: CGFloat = 5
                var cone = Path()
                cone.move(to: CGPoint(x: centerX - 4, y: topY))
                cone.addLine(to: CGPoint(x: centerX + 4, y: topY))
                cone.addLine(to: CGPoint(x: centerX + halfSpread, y: floorY))
                cone.addLine(to: CGPoint(x: centerX - halfSpread, y: floorY))
                cone.closeSubpath()

                let grad = Gradient(colors: [
                    color.opacity(0.68 * intensity * masterAlpha),
                    color.opacity(0.24 * intensity * masterAlpha),
                    color.opacity(0.03 * intensity * masterAlpha)
                ])
                ctx.fill(cone, with: .linearGradient(grad, startPoint: CGPoint(x: centerX, y: topY), endPoint: CGPoint(x: centerX, y: floorY)))

                // Fixture emitter dot
                let dot = CGRect(x: centerX - 3.5, y: topY - 2, width: 7, height: 4)
                ctx.fill(Path(roundedRect: dot, cornerRadius: 2), with: .color(Color.white.opacity(0.9 * intensity * masterAlpha)))

                // Floor light pool ellipse
                let poolRect = CGRect(x: centerX - halfSpread * 1.05, y: floorY - 5, width: halfSpread * 2.1, height: 11)
                ctx.fill(Path(ellipseIn: poolRect), with: .color(color.opacity(0.32 * intensity * masterAlpha)))
            }

            switch mode {
            case .allWhite:
                for i in 0..<5 {
                    let cx = size.width * CGFloat((Double(i) + 0.5) / 5.0)
                    drawCone(centerX: cx, halfSpread: size.width * 0.14, color: warmWhite, intensity: 0.95)
                }
            case .zoomWide:
                let spread = size.width * CGFloat(0.24 + 0.07 * (0.5 + 0.5 * sin(time * 2.0)))
                drawCone(centerX: size.width * 0.30, halfSpread: spread, color: liveColor, intensity: 0.92)
                drawCone(centerX: size.width * 0.70, halfSpread: spread, color: liveColor, intensity: 0.92)
            case .zoomNarrow:
                let spread = size.width * CGFloat(0.065 + 0.02 * (0.5 + 0.5 * sin(time * 2.4)))
                for i in 0..<4 {
                    let cx = size.width * CGFloat((Double(i) + 0.5) / 4.0)
                    drawCone(centerX: cx, halfSpread: spread, color: liveColor, intensity: 0.98)
                }
            case .airVentWarm:
                let amber = Color(red: 1.0, green: 0.64, blue: 0.22)
                let pulse = 0.78 + 0.22 * (0.5 + 0.5 * sin(time * 1.6))
                let strip = CGRect(x: size.width * 0.08, y: size.height * 0.24, width: size.width * 0.84, height: 6)
                let wash = CGRect(x: size.width * 0.06, y: size.height * 0.24, width: size.width * 0.88, height: size.height * 0.56)
                let grad = Gradient(colors: [amber.opacity(0.55 * pulse * masterAlpha), amber.opacity(0.03)])
                ctx.fill(Path(wash), with: .linearGradient(grad, startPoint: CGPoint(x: 0, y: wash.minY), endPoint: CGPoint(x: 0, y: wash.maxY)))
                ctx.fill(Path(roundedRect: strip, cornerRadius: 3), with: .color(Color(red: 1.0, green: 0.86, blue: 0.58).opacity(pulse * masterAlpha)))
            case .preset(let idx):
                let baseSpread: CGFloat = isZoomWide ? size.width * 0.16 : (isZoomNarrow ? size.width * 0.075 : size.width * 0.115)
                let count = 5
                for i in 0..<count {
                    let cx = size.width * CGFloat((Double(i) + 0.5) / Double(count))
                    let u = Double(i) / Double(count - 1)
                    let v: Double
                    switch idx % 5 {
                    case 0: // Flowing wave left -> right
                        v = 0.18 + 0.82 * (0.5 + 0.5 * sin(time * 2.6 - u * 4.2))
                    case 1: // Center-out symmetric breath
                        v = 0.18 + 0.82 * (0.5 + 0.5 * sin(time * 2.4 - abs(u - 0.5) * 5.0))
                    case 2: // Odd/even crisp alternate
                        let step = Int(floor(time * 2.4 + Double(idx))) % 2
                        v = (i % 2 == step) ? 0.96 : 0.12
                    case 3: // Sequential chase bead
                        let head = (time * 1.15).truncatingRemainder(dividingBy: 1.0)
                        let d = min(abs(head - u), 1.0 - abs(head - u))
                        v = d < 0.28 ? (1.0 - d / 0.28) : 0.10
                    default: // Soft architectural breath
                        v = 0.28 + 0.72 * (0.5 + 0.5 * sin(time * 1.8 + Double(idx) * 0.7))
                    }
                    drawCone(centerX: cx, halfSpread: baseSpread, color: liveColor, intensity: v)
                }
            }
        }
    }
}
