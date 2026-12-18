import SwiftUI
import SceneKit
import SceneKit.ModelIO
import ModelIO
import UIKit

enum HallCameraPreset: String, CaseIterable, Identifiable {
    case perspective = "大屏全景"
    case spiderWall = "幕墙视角"
    case alcoves = "展舱视角"
    case screenFocus = "大屏正视"

    var id: String { rawValue }

    /// Native SceneKit Y-up coordinates matching 0918.skp HallModel.usdz:
    /// X: [-7.8 Spider Glass Wall .. +7.52 Giant LED Screen]
    /// Y: [0.0 Epoxy Sand Floor .. 3.13 Stretch Ceiling Membrane .. 4.10 Roof]
    /// Z: [-10.5 North Alcoves .. +10.5 South Alcoves], open arena Z in [-4.7, +4.7]
    var position: SCNVector3 {
        switch self {
        case .perspective: return SCNVector3(-5.6, 1.85, 3.6)
        case .spiderWall:  return SCNVector3( 5.6, 1.85, -3.6)
        case .alcoves:     return SCNVector3(-3.8, 1.75, 3.8)
        case .screenFocus: return SCNVector3(-3.4, 1.72, 0.0)
        }
    }

    var lookAt: SCNVector3 {
        switch self {
        case .perspective: return SCNVector3( 7.2, 1.65, -0.8)
        case .spiderWall:  return SCNVector3(-7.6, 1.65,  0.8)
        case .alcoves:     return SCNVector3( 0.6, 1.65, -6.4)
        case .screenFocus: return SCNVector3( 7.52, 1.65, 0.0)
        }
    }
}

/// Snapshot of all live lighting/video/fog telemetry passed into SceneKit for 60fps updates
struct Hall3DSnapshot: Equatable {
    let membraneColorHex: String
    let membraneR: Int
    let membraneG: Int
    let membraneB: Int
    let membraneW: Int
    let membraneMaster: Double
    let membraneBlackout: Bool
    let madrixThumbKey: String
    let madrixThumbData: String?

    let screenMaster: Double
    let arenaThumbKey: String
    let arenaThumbData: String?

    let spotlightStates: [Bool]
    let spotAllWhite: Bool
    let spotZoomWide: Bool
    let spotZoomNarrow: Bool
    let airVentEffectOn: Bool
    let spotR: Int
    let spotG: Int
    let spotB: Int

    let laserStates: [Bool]
    let laserMasterOn: Bool
    let laserEffectRotateSlow: Bool
    let laserEffectRotateFast: Bool
    let laserEffectFan: Bool
    let laserR: Int
    let laserG: Int
    let laserB: Int

    let hallAllBright: Bool
    let hallAllBlack: Bool
    let fogIntensity: Double
    let showPlaying: Bool

    @MainActor
    static func from(store: ConsoleStore) -> Hall3DSnapshot {
        let state = store.state
        let lightMod = state?.moduleState(for: .lighting)
        let madrixMod = state?.moduleState(for: .madrix)
        let arenaMod = state?.moduleState(for: .arena)

        let gw = store.gatewayState
        let madrixLitKey = (madrixMod?.lit ?? [:]).first(where: { $0.value })?.key
        var mxKey = "S1P49"
        if let gwPreset = gw?.madrix?.preset, !gwPreset.isEmpty {
            mxKey = gwPreset
        } else if let lk = madrixLitKey, let idx = Int(lk.split(separator: ":").last ?? "0") {
            let btn = madrixMod?.pages.first?.buttons[safe: idx]
            mxKey = "S\(btn?.madrix?.storage ?? 1)P\(btn?.madrix?.place ?? (idx + 1))"
        } else if let s = state?.devices?.madrix?.storage?.value, !s.isEmpty,
                  let p = state?.devices?.madrix?.place?.value, !p.isEmpty {
            mxKey = "S\(s)P\(p)"
        }
        let mxThumb = state?.devices?.madrix?.places?[mxKey]?.thumb

        let arenaLitKey = (arenaMod?.lit ?? [:]).first(where: { $0.value })?.key
        var arKey = "L1:C5"
        if let gwClip = gw?.arena?.activeL1Clip, gwClip > 0 {
            arKey = "L1:C\(gwClip)"
        } else if let lk = arenaLitKey, let idx = Int(lk.split(separator: ":").last ?? "0") {
            let btn = arenaMod?.pages.first?.buttons[safe: idx]
            arKey = "L\(btn?.arena?.layer ?? 1):C\(btn?.arena?.clip ?? (idx + 1))"
        }
        let arThumb = state?.devices?.arena?.thumbs?[arKey]

        let spotStates = (70...79).map { lightMod?.isLit(page: 0, idx: $0) == true }
        let laserStates = (0...19).map { lightMod?.isLit(page: 0, idx: $0) == true }

        let fogMap: [(Int, Double)] = [
            (95, 1.0), (94, 0.65), (93, 0.42), (92, 0.30), (91, 0.22), (90, 0.14),
            (98, 0.25), (97, 0.15)
        ]
        var fogVal = 0.0
        for (idx, level) in fogMap {
            if lightMod?.isLit(page: 0, idx: idx) == true {
                fogVal = max(fogVal, level)
            }
        }
        if let gwFog = gw?.titan?.activeFogLevel, gwFog > 0 {
            switch gwFog {
            case 100...: fogVal = max(fogVal, 1.0)
            case 50..<100: fogVal = max(fogVal, 0.65)
            case 20..<50: fogVal = max(fogVal, 0.42)
            case 15..<20: fogVal = max(fogVal, 0.30)
            case 10..<15: fogVal = max(fogVal, 0.22)
            default: fogVal = max(fogVal, 0.14)
            }
        }

        let hex = String(format: "#%02X%02X%02X", store.madrixRed, store.madrixGreen, store.madrixBlue)
        let resolvedMembraneMaster = gw?.madrix?.master.map(Double.init) ?? (state?.devices?.madrix?.master ?? 255)
        let resolvedMembraneBlackout = gw?.madrix?.blackout ?? (state?.devices?.madrix?.blackout == true)
        let resolvedShowPlaying = gw?.openingShow?.playing ?? (state?.transport?.playing == true)

        return Hall3DSnapshot(
            membraneColorHex: hex,
            membraneR: store.madrixRed,
            membraneG: store.madrixGreen,
            membraneB: store.madrixBlue,
            membraneW: store.madrixWhite,
            membraneMaster: resolvedMembraneMaster,
            membraneBlackout: resolvedMembraneBlackout,
            madrixThumbKey: mxKey,
            madrixThumbData: mxThumb,
            screenMaster: state?.devices?.arena?.master ?? 255,
            arenaThumbKey: arKey,
            arenaThumbData: arThumb,
            spotlightStates: spotStates,
            spotAllWhite: lightMod?.isLit(page: 0, idx: 85) == true,
            spotZoomWide: lightMod?.isLit(page: 0, idx: 80) == true,
            spotZoomNarrow: lightMod?.isLit(page: 0, idx: 81) == true,
            airVentEffectOn: lightMod?.isLit(page: 0, idx: 88) == true,
            spotR: store.spotRed,
            spotG: store.spotGreen,
            spotB: store.spotBlue,
            laserStates: laserStates,
            laserMasterOn: lightMod?.isLit(page: 0, idx: 28) == true,
            laserEffectRotateSlow: lightMod?.isLit(page: 0, idx: 22) == true,
            laserEffectRotateFast: lightMod?.isLit(page: 0, idx: 23) == true,
            laserEffectFan: (lightMod?.isLit(page: 0, idx: 20) == true) || (lightMod?.isLit(page: 0, idx: 21) == true),
            laserR: store.laserRed,
            laserG: store.laserGreen,
            laserB: store.laserBlue,
            hallAllBright: lightMod?.isLit(page: 0, idx: 67) == true,
            hallAllBlack: lightMod?.isLit(page: 0, idx: 68) == true,
            fogIntensity: fogVal,
            showPlaying: resolvedShowPlaying
        )
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - Procedural Optical FX Textures (Volumetric Beam Gradient, Soft Floor Pool, Mist Particle)

private enum HallOpticalFX {
    static let softBeamGradient: UIImage = {
        let size = CGSize(width: 32, height: 128)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let colors = [
                UIColor.white.withAlphaComponent(0.50).cgColor,
                UIColor.white.withAlphaComponent(0.18).cgColor,
                UIColor.white.withAlphaComponent(0.0).cgColor
            ] as CFArray
            let space = CGColorSpaceCreateDeviceRGB()
            if let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.42, 1.0]) {
                ctx.cgContext.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: size.height), options: [])
            }
        }
    }()

    static let softRadialPool: UIImage = {
        let size = CGSize(width: 128, height: 128)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let colors = [
                UIColor.white.withAlphaComponent(0.80).cgColor,
                UIColor.white.withAlphaComponent(0.28).cgColor,
                UIColor.white.withAlphaComponent(0.0).cgColor
            ] as CFArray
            let space = CGColorSpaceCreateDeviceRGB()
            let center = CGPoint(x: 64, y: 64)
            if let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.45, 1.0]) {
                ctx.cgContext.drawRadialGradient(grad, startCenter: center, startRadius: 2, endCenter: center, endRadius: 62, options: [])
            }
        }
    }()

    static let softMistParticle: UIImage = {
        let size = CGSize(width: 64, height: 64)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let colors = [UIColor.white.withAlphaComponent(0.55).cgColor, UIColor.clear.cgColor] as CFArray
            let space = CGColorSpaceCreateDeviceRGB()
            let center = CGPoint(x: 32, y: 32)
            if let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawRadialGradient(grad, startCenter: center, startRadius: 2, endCenter: center, endRadius: 32, options: [])
            }
        }
    }()
}

// MARK: - SwiftUI Card Container with UMX HUD & Fullscreen Support

struct HallLive3DCard: View {
    @EnvironmentObject private var store: ConsoleStore
    @State private var cameraPreset: HallCameraPreset = .perspective
    @State private var cameraTrigger: Int = 0
    @State private var showFullscreen: Bool = false

    var body: some View {
        let snapshot = Hall3DSnapshot.from(store: store)
        cardBody(snapshot: snapshot, height: 360, isFullscreen: false)
            .fullScreenCover(isPresented: $showFullscreen) {
                ZStack {
                    ConsoleTheme.black.ignoresSafeArea()
                    cardBody(snapshot: Hall3DSnapshot.from(store: store), height: nil, isFullscreen: true)
                        .ignoresSafeArea(edges: .bottom)
                }
                .preferredColorScheme(.dark)
            }
    }

    private func cardBody(snapshot: Hall3DSnapshot, height: CGFloat?, isFullscreen: Bool) -> some View {
        VStack(spacing: 0) {
            // Top UMX Telemetry & Camera Switcher Bar
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Rectangle()
                        .fill(ConsoleTheme.neonGreen)
                        .frame(width: 6, height: 18)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("UMX 3D LIVE TWIN // 展厅实景 1:1 实时预览")
                            .font(ConsoleTheme.data(11, weight: .bold))
                            .tracking(1.2)
                            .foregroundStyle(ConsoleTheme.white)
                        Text("0918 原始三维模型 · 环氧彩砂 · 展舱出风口 · 爪件发光幕墙 · 落地主大屏")
                            .font(ConsoleTheme.data(9))
                            .foregroundStyle(ConsoleTheme.textMuted)
                    }
                }

                Spacer()

                HStack(spacing: 6) {
                    let activeSpots = snapshot.hallAllBlack ? 0 : ((snapshot.hallAllBright || snapshot.spotAllWhite) ? 10 : snapshot.spotlightStates.filter { $0 }.count)
                    let activeLasers = snapshot.hallAllBlack ? 0 : (snapshot.laserMasterOn ? 20 : snapshot.laserStates.filter { $0 }.count)
                    UMXTag(text: "灯膜 \(snapshot.membraneBlackout ? "BLK" : "\(Int(snapshot.membraneMaster/255*100))%")", variant: snapshot.membraneBlackout ? .error : .accent)
                    UMXTag(text: "激光 \(activeLasers)/20", variant: activeLasers > 0 ? .accent : .outline)
                    UMXTag(text: "射灯 \(activeSpots)/10", variant: activeSpots > 0 ? .accent : .outline)
                    if snapshot.fogIntensity > 0 {
                        UMXTag(text: "雾 \(Int(snapshot.fogIntensity * 100))%", variant: .purple)
                    }
                }

                HStack(spacing: 4) {
                    ForEach(HallCameraPreset.allCases) { preset in
                        let active = cameraPreset == preset
                        Button {
                            cameraPreset = preset
                            cameraTrigger += 1
                        } label: {
                            Text(preset.rawValue)
                                .font(ConsoleTheme.data(10, weight: .bold))
                                .foregroundStyle(active ? ConsoleTheme.black : ConsoleTheme.textSecondary)
                                .padding(.horizontal, 10)
                                .frame(height: 28)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(active ? ConsoleTheme.neonGreen : ConsoleTheme.black)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .glassCard(cornerRadius: 8, fill: ConsoleTheme.black, border: ConsoleTheme.divider)

                Button {
                    showFullscreen.toggle()
                } label: {
                    Image(systemName: isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(ConsoleTheme.white)
                        .frame(width: 34, height: 34)
                        .glassCard(cornerRadius: 8, fill: ConsoleTheme.g200, border: ConsoleTheme.g300)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(ConsoleTheme.g100)
            .overlay(alignment: .bottom) {
                Rectangle().fill(ConsoleTheme.divider).frame(height: 1)
            }

            // 3D SceneKit Viewport
            ZStack(alignment: .bottomLeading) {
                HallSceneKitRepresentable(
                    snapshot: snapshot,
                    cameraPreset: cameraPreset,
                    cameraTrigger: cameraTrigger
                )
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .frame(maxHeight: isFullscreen ? .infinity : height)

                HStack(spacing: 12) {
                    legendDot(color: Color(.sRGB, red: Double(snapshot.membraneR)/255, green: Double(snapshot.membraneG)/255, blue: Double(snapshot.membraneB)/255, opacity: 1), text: "灯膜 \(snapshot.membraneColorHex)")
                    legendDot(color: ConsoleTheme.neonPurple, text: "主大屏 \(snapshot.arenaThumbKey)")
                    if snapshot.airVentEffectOn {
                        UMXTag(text: "出风口暖光", variant: .accent)
                    }
                    if snapshot.showPlaying {
                        UMXTag(text: "SHOW LIVE", variant: .accent)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(ConsoleTheme.black.opacity(0.75))
                .overlay(Rectangle().stroke(ConsoleTheme.divider, lineWidth: 1))
                .padding(12)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: isFullscreen ? 0 : ConsoleTheme.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: isFullscreen ? 0 : ConsoleTheme.radiusCard, style: .continuous)
                .stroke(ConsoleTheme.divider, lineWidth: isFullscreen ? 0 : 1)
        )
    }

    private func legendDot(color: Color, text: String) -> some View {
        HStack(spacing: 6) {
            Rectangle().fill(color).frame(width: 8, height: 8)
            Text(text)
                .font(ConsoleTheme.data(10, weight: .bold))
                .foregroundStyle(ConsoleTheme.white)
        }
    }
}

// MARK: - SceneKit Real USDZ Exhibition Hall Renderer

private struct HallSceneKitRepresentable: UIViewRepresentable {
    let snapshot: Hall3DSnapshot
    let cameraPreset: HallCameraPreset
    let cameraTrigger: Int

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = UIColor(red: 0.04, green: 0.045, blue: 0.055, alpha: 1)
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = false
        view.rendersContinuously = true

        let scene = context.coordinator.buildHallScene()
        view.scene = scene
        view.pointOfView = context.coordinator.cameraNode

        context.coordinator.applyCamera(cameraPreset, animated: false, on: view)
        context.coordinator.update(with: snapshot)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        if context.coordinator.lastCameraTrigger != cameraTrigger {
            context.coordinator.lastCameraTrigger = cameraTrigger
            context.coordinator.applyCamera(cameraPreset, animated: true, on: uiView)
        }
        context.coordinator.update(with: snapshot)
    }

    final class Coordinator {
        let scene = SCNScene()
        let cameraNode = SCNNode()
        var lastCameraTrigger: Int = 0
        var lastSnapshot: Hall3DSnapshot?

        var ambientLightNode = SCNNode()
        var ceilingLights: [SCNNode] = []
        var screenLightNode: SCNNode?

        // Dynamically bound materials inside HallModel.usdz
        var membraneMaterials: [SCNMaterial] = []
        var spiderBacklightMaterials: [SCNMaterial] = []
        var screenMaterials: [SCNMaterial] = []
        var airVentMaterials: [SCNMaterial] = []

        // Real-time stage lighting fixtures overlaid at exact hall coordinates
        var spotlightLights: [SCNNode] = []
        var spotlightCones: [SCNNode] = []
        var spotlightPools: [SCNNode] = []

        var laserNodes: [SCNNode] = []
        var laserCoreMaterials: [SCNMaterial] = []
        var laserHaloMaterials: [SCNMaterial] = []
        var laserAnimatingMode: Int = 0

        var fogParticleSystems: [SCNParticleSystem] = []

        func buildHallScene() -> SCNScene {
            scene.background.contents = UIColor(red: 0.04, green: 0.045, blue: 0.055, alpha: 1.0)

            let cam = SCNCamera()
            cam.fieldOfView = 58
            cam.zNear = 0.15
            cam.zFar = 90
            cam.wantsHDR = true
            cam.exposureOffset = -0.18
            cam.bloomIntensity = 0.09
            cam.bloomThreshold = 1.25
            cam.bloomBlurRadius = 5
            cameraNode.camera = cam
            scene.rootNode.addChildNode(cameraNode)

            // Adaptive architectural fill light (bright cool-white when hall lights are on, dims naturally for show/blackout)
            let amb = SCNLight()
            amb.type = .ambient
            amb.intensity = 420
            amb.color = UIColor(red: 0.90, green: 0.93, blue: 0.98, alpha: 1.0)
            ambientLightNode.light = amb
            scene.rootNode.addChildNode(ambientLightNode)

            loadRealHallUSDZ()
            buildDistributedCeilingLighting()
            buildSpotlights()
            buildLasers()
            buildFogSystems()

            return scene
        }

        // 1. Load real 1:1 architectural model exported from 0918.skp (HallModel.usdz via ModelIO -> SceneKit)
        private func loadRealHallUSDZ() {
            guard let url = Bundle.main.url(forResource: "HallModel", withExtension: "usdz") else {
                return
            }
            let asset = MDLAsset(url: url)
            asset.loadTextures()
            let loaded = SCNScene(mdlAsset: asset)

            let container = SCNNode()
            container.name = "HallUSDZRoot"
            for child in loaded.rootNode.childNodes {
                container.addChildNode(child)
            }
            scene.rootNode.addChildNode(container)

            // Walk all geometry nodes and bind live controllable surfaces + polish PBR settings for SceneKit
            container.enumerateChildNodes { node, _ in
                guard let geo = node.geometry else { return }
                let nodeName = ((node.name ?? "") + " " + (node.parent?.name ?? "")).uppercased()

                for mat in geo.materials {
                    let matName = (mat.name ?? "").uppercased()

                    // Make thin architectural sheets double-sided so SketchUp winding never hides a wall/ceiling
                    if nodeName.contains("LIVE_") || matName.contains("LIVE_") ||
                       nodeName.contains("MAT_115") || matName.contains("FROSTED_GLASS") ||
                       nodeName.contains("MAT_130") || nodeName.contains("MAT_108") ||
                       nodeName.contains("MAT_110") || nodeName.contains("MAT_105") ||
                       nodeName.contains("MAT_104") || nodeName.contains("MAT_124") ||
                       nodeName.contains("MAT_098") || nodeName.contains("HALL_FLOOR") {
                        mat.isDoubleSided = true
                    }

                    // Bind live controllable surfaces by node, parent, or material name
                    if nodeName.contains("LIVE_MEMBRANE") || matName.contains("LIVE_MEMBRANE") {
                        mat.lightingModel = .physicallyBased
                        mat.roughness.contents = 0.95
                        mat.metalness.contents = 0.0
                        mat.isDoubleSided = true
                        self.membraneMaterials.append(mat)
                    } else if nodeName.contains("LIVE_BIGSCREEN") || matName.contains("LIVE_BIGSCREEN") {
                        mat.lightingModel = .physicallyBased
                        mat.roughness.contents = 0.94
                        mat.metalness.contents = 0.0
                        mat.isDoubleSided = true
                        self.screenMaterials.append(mat)
                    } else if nodeName.contains("LIVE_SPIDER_BACKLIGHT") || matName.contains("LIVE_SPIDER_BG") {
                        mat.lightingModel = .physicallyBased
                        mat.roughness.contents = 0.92
                        mat.metalness.contents = 0.0
                        mat.isDoubleSided = true
                        self.spiderBacklightMaterials.append(mat)
                    } else if nodeName.contains("LIVE_AIRVENT") || matName.contains("LIVE_AIRVENT") {
                        mat.lightingModel = .constant
                        mat.isDoubleSided = true
                        self.airVentMaterials.append(mat)
                    } else if nodeName.contains("HALL_FLOOR") || matName.contains("HALL_FLOOR") {
                        // Ensure smooth matte-satin epoxy colored-sand finish without point-light specular blobs
                        mat.roughness.contents = 0.72
                        mat.metalness.contents = 0.02
                    } else if matName.contains("FROSTED_GLASS") || nodeName.contains("MAT_115") {
                        mat.transparency = 0.14
                        mat.blendMode = .alpha
                        mat.writesToDepthBuffer = false
                    }
                }
            }
        }

        // 2. Soft Overhead Stretch-Ceiling Illumination Wash + Big Screen Bounce
        private func buildDistributedCeilingLighting() {
            let positions: [(Float, Float)] = [
                (-3.0, -2.0), (0.0, -2.0), (3.0, -2.0),
                (-3.0,  2.0), (0.0,  2.0), (3.0,  2.0)
            ]
            for (lx, lz) in positions {
                let node = SCNNode()
                let light = SCNLight()
                light.type = .omni
                light.intensity = 150
                light.attenuationStartDistance = 1.8
                light.attenuationEndDistance = 14.0
                node.light = light
                node.position = SCNVector3(lx, 2.85, lz)
                scene.rootNode.addChildNode(node)
                ceilingLights.append(node)
            }

            let sLight = SCNNode()
            sLight.light = SCNLight()
            sLight.light?.type = .omni
            sLight.light?.intensity = 45
            sLight.light?.color = UIColor(red: 0.90, green: 0.93, blue: 1.0, alpha: 1)
            sLight.light?.attenuationStartDistance = 2.0
            sLight.light?.attenuationEndDistance = 12.0
            sLight.position = SCNVector3(4.8, 1.9, 0.0)
            scene.rootNode.addChildNode(sLight)
            self.screenLightNode = sLight
        }

        // 3. 10 Real Physical Downlight Spotlights aligned to the exhibition hall perimeter
        private func buildSpotlights() {
            let zCoords: [Float] = [-5.4, -2.7, 0.0, 2.7, 5.4]
            let coords: [(Float, Float)] = zCoords.map { (-6.0, $0) } + zCoords.map { (6.0, $0) }
            let spotY: Float = 3.04

            for (sx, sz) in coords {
                let spotNode = SCNNode()
                let spot = SCNLight()
                spot.type = .spot
                spot.intensity = 320
                spot.spotInnerAngle = 28
                spot.spotOuterAngle = 56
                spot.attenuationStartDistance = 0.8
                spot.attenuationEndDistance = 7.5
                spotNode.light = spot
                spotNode.position = SCNVector3(sx, spotY, sz)
                spotNode.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
                spotNode.isHidden = true
                scene.rootNode.addChildNode(spotNode)
                spotlightLights.append(spotNode)

                // Delicate volumetric air-haze cone (nearly invisible in clear air, glows softly in fog)
                let coneGeo = SCNCone(topRadius: 0.05, bottomRadius: 1.15, height: 3.0)
                let coneMat = SCNMaterial()
                coneMat.lightingModel = .constant
                coneMat.diffuse.contents = UIColor.white.withAlphaComponent(0.016)
                coneMat.transparent.contents = HallOpticalFX.softBeamGradient
                coneMat.transparencyMode = .aOne
                coneMat.blendMode = .add
                coneMat.writesToDepthBuffer = false
                coneMat.isDoubleSided = true
                coneGeo.materials = [coneMat]
                let coneNode = SCNNode(geometry: coneGeo)
                coneNode.position = SCNVector3(sx, spotY - 1.52, sz)
                coneNode.isHidden = true
                scene.rootNode.addChildNode(coneNode)
                spotlightCones.append(coneNode)

                // Soft feathered floor light pool
                let poolPlane = SCNPlane(width: 2.6, height: 2.6)
                let poolMat = SCNMaterial()
                poolMat.lightingModel = .constant
                poolMat.diffuse.contents = UIColor.white.withAlphaComponent(0.07)
                poolMat.transparent.contents = HallOpticalFX.softRadialPool
                poolMat.transparencyMode = .aOne
                poolMat.blendMode = .add
                poolMat.writesToDepthBuffer = false
                poolPlane.materials = [poolMat]
                let poolNode = SCNNode(geometry: poolPlane)
                poolNode.position = SCNVector3(sx, 0.015, sz)
                poolNode.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
                poolNode.isHidden = true
                scene.rootNode.addChildNode(poolNode)
                spotlightPools.append(poolNode)
            }
        }

        // 4. 20 Recessed Stage Lasers inside the 4 Real Dark Ceiling Linear Tracks
        private func buildLasers() {
            // Exact X positions of the 4 ceiling recessed tracks in 0918.skp!
            let trackX: [Float] = [-5.45, -1.83, 1.83, 5.10]
            let rowsZ: [Float] = [-3.6, -1.8, 0.0, 1.8, 3.6]

            for lx in trackX {
                for lz in rowsZ {
                    let pivot = SCNNode()
                    pivot.position = SCNVector3(lx, 3.08, lz)

                    // Razor-sharp hot core filament
                    let coreGeo = SCNCylinder(radius: 0.007, height: 3.6)
                    let coreMat = SCNMaterial()
                    coreMat.lightingModel = .constant
                    coreMat.diffuse.contents = UIColor.white.withAlphaComponent(0.95)
                    coreMat.blendMode = .add
                    coreMat.writesToDepthBuffer = false
                    coreGeo.materials = [coreMat]
                    let coreNode = SCNNode(geometry: coreGeo)
                    coreNode.position = SCNVector3(0, -1.8, 0)
                    pivot.addChildNode(coreNode)

                    // Colored outer laser sheath
                    let haloGeo = SCNCylinder(radius: 0.026, height: 3.6)
                    let haloMat = SCNMaterial()
                    haloMat.lightingModel = .constant
                    haloMat.diffuse.contents = UIColor(red: 0.855, green: 0.988, blue: 0.031, alpha: 0.45)
                    haloMat.blendMode = .add
                    haloMat.writesToDepthBuffer = false
                    haloGeo.materials = [haloMat]
                    let haloNode = SCNNode(geometry: haloGeo)
                    haloNode.position = SCNVector3(0, -1.8, 0)
                    pivot.addChildNode(haloNode)

                    let baseTiltZ: Float = lx < 0 ? 0.14 : -0.14
                    pivot.eulerAngles = SCNVector3(0, 0, baseTiltZ)
                    pivot.isHidden = true

                    scene.rootNode.addChildNode(pivot)
                    laserNodes.append(pivot)
                    laserCoreMaterials.append(coreMat)
                    laserHaloMaterials.append(haloMat)
                }
            }
        }

        // 5. Fog Machine Haze Particle Systems
        private func buildFogSystems() {
            let fogCoords: [(Float, Float)] = [
                (-3.2, -4.6), (0.0, -4.6), (3.2, -4.6),
                (-3.2,  4.6), (0.0,  4.6), (3.2,  4.6),
            ]
            for (fx, fz) in fogCoords {
                let ps = SCNParticleSystem()
                ps.particleImage = HallOpticalFX.softMistParticle
                ps.birthRate = 0
                ps.particleLifeSpan = 4.5
                ps.particleLifeSpanVariation = 1.5
                ps.particleSize = 2.6
                ps.particleSizeVariation = 1.1
                ps.particleVelocity = 0.85
                ps.particleVelocityVariation = 0.35
                ps.emittingDirection = SCNVector3(0, -0.45, fz < 0 ? 0.85 : -0.85)
                ps.spreadingAngle = 55
                ps.particleColor = UIColor(white: 0.88, alpha: 0.14)
                ps.blendMode = .additive
                ps.isAffectedByGravity = false
                ps.isLightingEnabled = false

                let node = SCNNode()
                node.position = SCNVector3(fx, 2.85, fz)
                node.addParticleSystem(ps)
                scene.rootNode.addChildNode(node)
                fogParticleSystems.append(ps)
            }
        }

        func applyCamera(_ preset: HallCameraPreset, animated: Bool, on view: SCNView) {
            let apply = {
                self.cameraNode.position = preset.position
                self.cameraNode.look(at: preset.lookAt)
                view.pointOfView = self.cameraNode
            }
            if animated {
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0.65
                SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                apply()
                SCNTransaction.commit()
            } else {
                apply()
            }
        }

        func update(with s: Hall3DSnapshot) {
            if lastSnapshot == s { return }
            lastSnapshot = s

            // 1. Ceiling Stretch Membranes + Spider Curtain Wall Backlight + Adaptive Room Ambient
            let mxBright = (s.membraneBlackout || s.hallAllBlack) ? 0.0 : max(0.0, min(1.0, s.membraneMaster / 255.0))
            let r = CGFloat(s.membraneR) / 255.0
            let g = CGFloat(s.membraneG) / 255.0
            let b = CGFloat(s.membraneB) / 255.0
            // Slight cool-daylight balance at pure white so it matches the video's crisp silver-white tone!
            let emitColor = UIColor(red: r * mxBright * 0.94, green: g * mxBright * 0.96, blue: b * mxBright, alpha: 1.0)
            let mxImg = ThumbnailCache.shared.image(forKey: "mx3d_\(s.madrixThumbKey)", dataURI: s.madrixThumbData)

            for mat in membraneMaterials {
                if mxBright <= 0.01 {
                    mat.diffuse.contents = UIColor(white: 0.22, alpha: 1)
                    mat.emission.contents = UIColor.black
                    mat.emission.intensity = 1.0
                    mat.multiply.contents = UIColor.white
                } else if let mxImg {
                    mat.diffuse.contents = UIColor(white: 0.25, alpha: 1)
                    mat.emission.contents = mxImg
                    mat.emission.intensity = CGFloat(mxBright * 0.92)
                    mat.multiply.contents = UIColor(red: max(0.10, r * 0.95), green: max(0.10, g * 0.97), blue: max(0.10, b), alpha: 1)
                } else {
                    mat.diffuse.contents = UIColor(white: 0.25, alpha: 1)
                    mat.emission.contents = emitColor
                    mat.emission.intensity = 0.95
                    mat.multiply.contents = UIColor.white
                }
            }

            // Spider-clamp luminous wall mirrors hall atmosphere softly
            for mat in spiderBacklightMaterials {
                if mxBright <= 0.01 {
                    mat.diffuse.contents = UIColor(white: 0.14, alpha: 1)
                    mat.emission.contents = UIColor.black
                } else {
                    mat.diffuse.contents = UIColor(white: 0.30, alpha: 1)
                    mat.emission.contents = emitColor
                    mat.emission.intensity = 0.82
                }
            }

            // Adaptive architectural ambient fill: airy & bright when white, immersive & saturated when colored or blacked out!
            let tintColor = UIColor(red: max(0.12, r), green: max(0.12, g), blue: max(0.12, b), alpha: 1)
            ambientLightNode.light?.color = UIColor(
                red: 0.65 + 0.30 * r,
                green: 0.67 + 0.30 * g,
                blue: 0.72 + 0.28 * b,
                alpha: 1.0
            )
            ambientLightNode.light?.intensity = s.hallAllBlack ? 75 : (130 + CGFloat(mxBright) * 320)

            for lNode in ceilingLights {
                lNode.light?.color = tintColor
                lNode.light?.intensity = CGFloat(mxBright) * 165
            }

            // 2. Giant Floor-to-Ceiling LED Screen (Resolume Arena Live Feed)
            let arBright = s.hallAllBlack ? 0.0 : max(0.0, min(1.0, s.screenMaster / 255.0))
            let arImg = ThumbnailCache.shared.image(forKey: "ar3d_\(s.arenaThumbKey)", dataURI: s.arenaThumbData)
            for sm in screenMaterials {
                if arBright <= 0.01 {
                    sm.diffuse.contents = UIColor(white: 0.04, alpha: 1)
                    sm.emission.contents = UIColor.black
                    sm.emission.intensity = 1.0
                    sm.multiply.contents = UIColor.white
                } else if let arImg {
                    sm.diffuse.contents = UIColor(white: 0.08, alpha: 1)
                    sm.emission.contents = arImg
                    sm.emission.intensity = CGFloat(arBright * 0.90)
                    sm.multiply.contents = UIColor.white
                } else {
                    sm.diffuse.contents = UIColor(white: 0.12, alpha: 1)
                    sm.emission.contents = UIColor(red: 0.85 * arBright, green: 0.88 * arBright, blue: 0.96 * arBright, alpha: 1)
                    sm.emission.intensity = 0.85
                    sm.multiply.contents = UIColor.white
                }
            }
            screenLightNode?.light?.intensity = CGFloat(arBright) * 48

            // 3. Alcove Overhead Linear Air-Vent Warm Lighting (后出风口效果 0:88)
            let ventOn = !s.hallAllBlack && (s.airVentEffectOn || s.hallAllBright || mxBright > 0.3)
            let ventStrength: CGFloat = s.hallAllBlack ? 0.0 : (s.airVentEffectOn ? 1.0 : (ventOn ? 0.58 : 0.0))
            for vm in airVentMaterials {
                if ventStrength <= 0.01 {
                    vm.diffuse.contents = UIColor(white: 0.08, alpha: 1)
                    vm.emission.contents = UIColor.black
                } else {
                    let warmAmber = UIColor(red: 1.0 * ventStrength, green: 0.64 * ventStrength, blue: 0.22 * ventStrength, alpha: 1)
                    vm.diffuse.contents = warmAmber
                    vm.emission.contents = warmAmber
                }
            }

            // 4. 10 Physical Spotlights
            let spotColor: UIColor = s.spotAllWhite || s.hallAllBright
                ? UIColor(red: 1.0, green: 0.97, blue: 0.92, alpha: 1.0)
                : UIColor(red: CGFloat(s.spotR)/255, green: CGFloat(s.spotG)/255, blue: CGFloat(s.spotB)/255, alpha: 1)
            let beamScale: Float = s.spotZoomWide ? 1.38 : (s.spotZoomNarrow ? 0.62 : 1.0)
            let outerAngle: CGFloat = s.spotZoomWide ? 64 : (s.spotZoomNarrow ? 28 : 52)
            let coneAlpha = CGFloat(0.014 + s.fogIntensity * 0.085)

            for i in 0..<min(spotlightLights.count, s.spotlightStates.count) {
                let on = !s.hallAllBlack && (s.spotlightStates[i] || s.hallAllBright || s.spotAllWhite)
                spotlightLights[i].isHidden = !on
                spotlightLights[i].light?.color = spotColor
                spotlightLights[i].light?.spotOuterAngle = outerAngle

                spotlightCones[i].isHidden = !on
                spotlightCones[i].scale = SCNVector3(beamScale, 1.0, beamScale)
                spotlightCones[i].geometry?.firstMaterial?.diffuse.contents = spotColor.withAlphaComponent(coneAlpha)

                spotlightPools[i].isHidden = !on
                spotlightPools[i].scale = SCNVector3(beamScale, beamScale, 1.0)
                spotlightPools[i].geometry?.firstMaterial?.diffuse.contents = spotColor.withAlphaComponent(0.06)
            }

            // 5. 20 Dual-Layer Stage Lasers
            let laserColor = UIColor(red: CGFloat(s.laserR)/255, green: CGFloat(s.laserG)/255, blue: CGFloat(s.laserB)/255, alpha: 0.55)
            let targetMode = s.laserEffectRotateFast ? 2 : (s.laserEffectRotateSlow ? 1 : (s.laserEffectFan ? 3 : 0))

            for i in 0..<min(laserNodes.count, s.laserStates.count) {
                let on = !s.hallAllBlack && (s.laserStates[i] || s.laserMasterOn)
                laserNodes[i].isHidden = !on
                laserHaloMaterials[i].diffuse.contents = laserColor
                laserCoreMaterials[i].diffuse.contents = UIColor.white.withAlphaComponent(0.92)
            }

            if targetMode != laserAnimatingMode {
                laserAnimatingMode = targetMode
                for (i, node) in laserNodes.enumerated() {
                    node.removeAction(forKey: "laserSweep")
                    let baseTiltZ: Float = (i < 10) ? 0.14 : -0.14
                    if targetMode == 0 {
                        node.eulerAngles = SCNVector3(0, 0, baseTiltZ)
                    } else {
                        let dur: TimeInterval = (targetMode == 2) ? 0.85 : ((targetMode == 1) ? 2.4 : 1.5)
                        let amp: CGFloat = (targetMode == 3) ? 0.50 : 0.32
                        let swingA = SCNAction.rotateTo(x: amp, y: 0, z: CGFloat(baseTiltZ) + amp * 0.7, duration: dur)
                        swingA.timingMode = .easeInEaseOut
                        let swingB = SCNAction.rotateTo(x: -amp, y: 0, z: CGFloat(baseTiltZ) - amp * 0.7, duration: dur)
                        swingB.timingMode = .easeInEaseOut
                        node.runAction(SCNAction.repeatForever(SCNAction.sequence([swingA, swingB])), forKey: "laserSweep")
                    }
                }
            }

            // 6. Fog Mist Particle Systems
            let mistColor = UIColor(
                red: 0.55 + 0.45 * r,
                green: 0.55 + 0.45 * g,
                blue: 0.55 + 0.45 * b,
                alpha: CGFloat(0.06 + s.fogIntensity * 0.16)
            )
            for ps in fogParticleSystems {
                ps.birthRate = CGFloat(s.fogIntensity * 14.0)
                ps.particleColor = mistColor
            }
        }
    }
}
