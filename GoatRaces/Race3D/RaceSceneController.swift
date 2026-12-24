import SceneKit
import UIKit

/// Where things sit in the 3D scene. +X runs down the course, +Y is up, the camera stands on +Z.
enum RaceLayout {
    static let laneWidth: Float = 1.05
    static let furlongLength: Float = 3.2

    static func laneZ(_ index: Int, of count: Int) -> Float {
        (Float(index) - Float(count - 1) / 2) * laneWidth
    }
}

/// Owns the SceneKit scene for one race and animates it.
///
/// The SwiftUI layer stays the source of truth for the race: it replays `RaceResult.rolls` and
/// pushes each roll's positions in with `setPositions`. This class only decides how that *looks* —
/// goats ease towards their furlong with a gallop, and the camera frames the pack.
final class RaceSceneController: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let cameraNode = SCNNode()

    private let config: RaceConfig
    private let goats: [GoatNode]
    private let trackLength: Float
    private let tanHalfHorizontalFOV: Float

    // Written on the main thread, read on the render thread.
    private enum Stage {
        case lineup
        case racing
        case finished(winner: Int)
    }
    private let lock = NSLock()
    private var stage: Stage = .lineup
    private var targetFurlongs: [Float]
    private var pendingPulses: [Int] = []
    private var rendered = false

    /// True once the first frame is on screen (shaders compiled, textures uploaded).
    var hasRenderedFirstFrame: Bool {
        lock.lock()
        defer { lock.unlock() }
        return rendered
    }

    // Render-thread state.
    private var xs: [Float]
    private var velocities: [Float]
    private var lastTime: TimeInterval?
    private var firstTime: TimeInterval?
    private var cameraPosition = simd_float3(13, 3, 10)
    private var cameraLook = simd_float3(0, 0.8, 0)
    private var cameraPositionVelocity = simd_float3(repeating: 0)
    private var cameraLookVelocity = simd_float3(repeating: 0)
    private var cameraPlaced = false
    private var finale: Float = 0
    private var crossedAt: TimeInterval?

    init(config: RaceConfig) {
        self.config = config
        trackLength = Float(config.furlongs) * RaceLayout.furlongLength
        targetFurlongs = Array(repeating: 0, count: config.goatCount)
        xs = Array(repeating: -GoatNode.noseOffset, count: config.goatCount)
        velocities = Array(repeating: 0, count: config.goatCount)

        let fieldOfView: Float = 44
        tanHalfHorizontalFOV = tan(fieldOfView * .pi / 360) * (16.0 / 9.0)

        let assets = RaceAssets.templates
        goats = Goat.roster.prefix(config.goatCount).enumerated().map { index, goat in
            let node = GoatNode(goat: goat, laneIndex: index, template: assets.goat)
            node.root.position = SCNVector3(-GoatNode.noseOffset, 0, RaceLayout.laneZ(index, of: config.goatCount))
            return node
        }
        super.init()

        buildEnvironment()
        buildCourse()
        buildCoast(assets.coast)
        goats.forEach { scene.rootNode.addChildNode($0.root) }
        buildCamera(fieldOfView: CGFloat(fieldOfView))
    }

    // MARK: Driving the race (main thread)

    /// The countdown is over: leave the line-up shot and start following the pack.
    func beginRace() {
        lock.lock()
        stage = .racing
        lock.unlock()
    }

    func setPositions(_ positions: [Int]) {
        lock.lock()
        for (index, position) in positions.enumerated() where index < targetFurlongs.count {
            let furlongs = Float(min(position, config.furlongs))
            if furlongs > targetFurlongs[index] {
                pendingPulses.append(index)
            }
            targetFurlongs[index] = furlongs
        }
        lock.unlock()
    }

    /// The winner runs on through the line and celebrates; everyone else pulls up.
    func finish(winner: Int) {
        lock.lock()
        targetFurlongs[winner] = Float(config.furlongs) + 1.0
        stage = .finished(winner: winner)
        lock.unlock()
    }

    // MARK: Scene construction

    private func buildEnvironment() {
        let sky = SceneTextures.sky()
        scene.background.contents = sky
        scene.lightingEnvironment.contents = sky
        scene.lightingEnvironment.intensity = 0.8
        scene.fogColor = SceneTextures.horizonColor
        scene.fogStartDistance = 160
        scene.fogEndDistance = 760
        scene.fogDensityExponent = 1.4

        let sun = SCNLight()
        sun.type = .directional
        sun.color = UIColor(red: 1.0, green: 0.96, blue: 0.88, alpha: 1)
        sun.intensity = 1500
        sun.castsShadow = true
        sun.shadowColor = UIColor(red: 0.02, green: 0.03, blue: 0.08, alpha: 0.9)
        sun.shadowRadius = 4
        sun.shadowSampleCount = 16
        sun.shadowMapSize = CGSize(width: 4096, height: 4096)
        // One fixed shadow box over the whole course and the buildings behind it.
        sun.automaticallyAdjustsShadowProjection = false
        sun.orthographicScale = 46
        sun.zNear = 10
        sun.zFar = 260
        let sunNode = SCNNode()
        sunNode.light = sun
        // Sun ahead of the goats and on the camera's side, so faces and flanks are lit.
        let direction = simd_normalize(simd_float3(-0.38, -1.0, -0.62))
        let shadowCentre = simd_float3(trackLength / 2 + 2, 0, -9)
        sunNode.simdPosition = shadowCentre - direction * 130
        sunNode.simdLook(at: shadowCentre)
        scene.rootNode.addChildNode(sunNode)

        let fill = SCNLight()
        fill.type = .directional
        fill.color = UIColor(red: 0.75, green: 0.86, blue: 1.0, alpha: 1)
        fill.intensity = 260
        let fillNode = SCNNode()
        fillNode.light = fill
        fillNode.simdPosition = simd_float3(-60, 40, -40)
        fillNode.simdLook(at: .zero)
        scene.rootNode.addChildNode(fillNode)
    }

    private func flat(width: CGFloat, depth: CGFloat, material: SCNMaterial, x: Float, y: Float, z: Float) -> SCNNode {
        let plane = SCNPlane(width: width, height: depth)
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.eulerAngles.x = -.pi / 2
        node.position = SCNVector3(x, y, z)
        node.castsShadow = false
        scene.rootNode.addChildNode(node)
        return node
    }

    private func buildCourse() {
        let lanes = config.goatCount
        let halfWidth = Float(lanes) * RaceLayout.laneWidth / 2

        // Beach sand everywhere, with a groomed, slightly damper strip for the course.
        let sand = SCNMaterial.surface(SceneTextures.sand(base: UIColor(red: 0.93, green: 0.80, blue: 0.56, alpha: 1), raked: false), roughness: 1)
        sand.diffuse.wrapS = .repeat
        sand.diffuse.wrapT = .repeat
        sand.diffuse.contentsTransform = SCNMatrix4MakeScale(420, 420, 1)
        sand.diffuse.mipFilter = .linear
        _ = flat(width: 2400, depth: 2400, material: sand, x: 0, y: 0, z: 0)

        let course = SCNMaterial.surface(SceneTextures.sand(base: UIColor(red: 0.85, green: 0.60, blue: 0.36, alpha: 1), raked: true), roughness: 1)
        course.diffuse.wrapS = .repeat
        course.diffuse.wrapT = .repeat
        let courseLength = CGFloat(trackLength) + 20
        course.diffuse.contentsTransform = SCNMatrix4MakeScale(Float(courseLength) / 3, (halfWidth * 2 + 1.2) / 3, 1)
        course.diffuse.mipFilter = .linear
        _ = flat(width: courseLength, depth: CGFloat(halfWidth * 2 + 1.2), material: course, x: trackLength / 2, y: 0.012, z: 0)

        func line(alpha: CGFloat) -> SCNMaterial {
            let m = SCNMaterial.surface(UIColor(white: 1, alpha: 1), roughness: 1)
            m.transparency = alpha
            m.writesToDepthBuffer = false
            return m
        }
        let laneLine = line(alpha: 0.7)
        for i in 0...lanes {
            let z = -halfWidth + Float(i) * RaceLayout.laneWidth
            _ = flat(width: CGFloat(trackLength), depth: i == 0 || i == lanes ? 0.12 : 0.06, material: laneLine,
                     x: trackLength / 2, y: 0.02, z: z)
        }
        let furlongLine = line(alpha: 0.4)
        for furlong in 0..<config.furlongs {
            _ = flat(width: furlong == 0 ? 0.16 : 0.07, depth: CGFloat(halfWidth * 2),
                     material: furlong == 0 ? laneLine : furlongLine,
                     x: Float(furlong) * RaceLayout.furlongLength, y: 0.021, z: 0)
        }

        // Numbered pads behind the start line, in each goat's colour.
        for (index, goat) in Goat.roster.prefix(lanes).enumerated() {
            let pad = SCNMaterial.decal(SceneTextures.lanePad(goat.number, color: UIColor(goat.color)))
            _ = flat(width: 0.9, depth: 0.9, material: pad, x: -3.0, y: 0.024, z: RaceLayout.laneZ(index, of: lanes))
        }

        // Furlong boards along the far rope.
        for furlong in 1..<config.furlongs {
            let x = Float(furlong) * RaceLayout.furlongLength
            let post = SCNCylinder(radius: 0.05, height: 1.5)
            post.materials = [SCNMaterial.surface(UIColor(white: 0.97, alpha: 1))]
            let postNode = SCNNode(geometry: post)
            postNode.position = SCNVector3(x, 0.75, -halfWidth - 0.9)
            scene.rootNode.addChildNode(postNode)
            let board = SCNPlane(width: 0.85, height: 0.85)
            board.materials = [SCNMaterial.surface(SceneTextures.furlongSign(furlong), roughness: 0.8)]
            let boardNode = SCNNode(geometry: board)
            boardNode.position = SCNVector3(x, 1.75, -halfWidth - 0.84)
            scene.rootNode.addChildNode(boardNode)
        }

        // Finish: chequered strip on the sand and a branded gantry overhead.
        let strip = SCNMaterial.surface(SceneTextures.checkerStrip(), roughness: 1)
        _ = flat(width: 0.9, depth: CGFloat(halfWidth * 2), material: strip, x: trackLength + 0.45, y: 0.022, z: 0)

        let white = SCNMaterial.surface(UIColor(white: 0.97, alpha: 1), roughness: 0.6)
        let gold = SCNMaterial.surface(UIColor(red: 0.95, green: 0.71, blue: 0.20, alpha: 1), roughness: 0.35)
        let postZ = halfWidth + 0.75
        for side in [-postZ, postZ] {
            let post = SCNCylinder(radius: 0.13, height: 4.9)
            post.materials = [white]
            let postNode = SCNNode(geometry: post)
            postNode.position = SCNVector3(trackLength + 0.45, 2.45, side)
            scene.rootNode.addChildNode(postNode)
            let ball = SCNSphere(radius: 0.22)
            ball.materials = [gold]
            let ballNode = SCNNode(geometry: ball)
            ballNode.position = SCNVector3(trackLength + 0.45, 5.0, side)
            scene.rootNode.addChildNode(ballNode)
        }
        let bannerFace = SCNMaterial.surface(SceneTextures.finishBanner(), roughness: 0.8)
        let banner = SCNBox(width: CGFloat(postZ * 2), height: CGFloat(postZ * 2) * 192 / 2048, length: 0.08, chamferRadius: 0)
        banner.materials = [bannerFace, white, bannerFace, white, white, white]
        let bannerNode = SCNNode(geometry: banner)
        bannerNode.eulerAngles.y = .pi / 2
        bannerNode.position = SCNVector3(trackLength + 0.45, 4.1, 0)
        scene.rootNode.addChildNode(bannerNode)
    }

    private func buildCoast(_ template: SCNNode) {
        let coast = template.clone()
        scene.rootNode.addChildNode(coast)

        // Signs hang on empties placed in Blender. Columns: the sign's x / y / normal in asset space,
        // facing the beach (-Y).
        func hang(_ image: UIImage, on anchor: String, width: CGFloat, height: CGFloat, glow: CGFloat) {
            guard let node = coast.childNode(withName: anchor, recursively: true) else { return }
            let plane = SCNPlane(width: width, height: height)
            let material = SCNMaterial.surface(image, roughness: 0.8)
            material.emission.contents = image
            material.emission.intensity = glow
            plane.materials = [material]
            let sign = SCNNode(geometry: plane)
            sign.castsShadow = false
            sign.simdTransform = simd_float4x4(columns: (
                simd_float4(1, 0, 0, 0), simd_float4(0, 0, 1, 0), simd_float4(0, -1, 0, 0), simd_float4(0, 0, 0, 1)))
            node.addChildNode(sign)
        }
        hang(SceneTextures.logoTexture(), on: "MarketLogoSign", width: 2.84, height: 2.84, glow: 0.45)
        hang(SceneTextures.marketBandSign(Theme.venueName), on: "MarketBandSign", width: 5.5, height: 0.79, glow: 0.3)
        hang(SceneTextures.venueBanner(title: Theme.eventName, subtitle: "Win a \(Theme.prizeHeadline)"),
             on: "VenueSign", width: 8.6, height: 1.34, glow: 0.15)

        // Ambient life. Positions and axes are in asset space: +Y is away from the camera, +Z is up.
        if let ferry = coast.childNode(withName: "Ferry", recursively: true) {
            ferry.position = SCNVector3(-170, 165, 0)
            ferry.runAction(.moveBy(x: 150, y: 0, z: 0, duration: 110))
        }
        if let gulls = coast.childNode(withName: "Gulls", recursively: true) {
            gulls.position = SCNVector3(-20, 36, 17)
            gulls.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: 2 * .pi, duration: 24)))
        }
        if let clouds = coast.childNode(withName: "Clouds", recursively: true) {
            clouds.runAction(.moveBy(x: 40, y: 0, z: 0, duration: 200))
        }
        func bob(_ name: String, x: CGFloat, y: CGFloat, z: CGFloat, duration: TimeInterval) {
            guard let node = coast.childNode(withName: name, recursively: true) else { return }
            let out = SCNAction.moveBy(x: x, y: y, z: z, duration: duration)
            out.timingMode = .easeInEaseOut
            node.runAction(.repeatForever(.sequence([out, out.reversed()])))
        }
        bob("Foam", x: 0, y: -0.45, z: 0, duration: 2.3)
        bob("Whitecaps", x: 1.6, y: 0.5, z: 0, duration: 3.4)
        bob("Boats", x: 0, y: 0, z: 0.09, duration: 1.7)
    }

    private func buildCamera(fieldOfView: CGFloat) {
        let camera = SCNCamera()
        camera.fieldOfView = fieldOfView
        camera.zNear = 0.3
        camera.zFar = 1600
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.exposureOffset = -0.4
        camera.bloomIntensity = 0.35
        camera.bloomThreshold = 0.95
        camera.bloomBlurRadius = 10
        camera.saturation = 1.18
        camera.contrast = 0.08
        cameraNode.camera = camera
        scene.rootNode.addChildNode(cameraNode)
    }

    // MARK: Per-frame update (render thread)

    func renderer(_ renderer: SCNSceneRenderer, didRenderScene scene: SCNScene, atTime time: TimeInterval) {
        lock.lock()
        rendered = true
        lock.unlock()
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let start = firstTime ?? time
        firstTime = start
        let dt = Float(min(max(time - (lastTime ?? time), 0), 0.05))
        lastTime = time
        let elapsed = Float(time - start)

        lock.lock()
        let stage = self.stage
        let targets = targetFurlongs
        let pulses = pendingPulses
        pendingPulses.removeAll()
        lock.unlock()

        for index in pulses {
            goats[index].pulseMarker()
        }

        var winner: Int?
        if case .finished(let index) = stage {
            winner = index
            if crossedAt == nil, xs[index] + GoatNode.noseOffset >= trackLength {
                crossedAt = time
                launchConfetti(overLane: index)
            }
        }
        let celebration = crossedAt.map { Float(time - $0) }

        for (index, goat) in goats.enumerated() {
            let targetX = targets[index] * RaceLayout.furlongLength - GoatNode.noseOffset
            xs[index] = Self.smoothDamp(xs[index], targetX, &velocities[index], smoothTime: 0.32, dt: dt)
            let mood: GoatNode.Mood
            if index == winner, let celebration {
                mood = .celebrating(elapsed: celebration)
            } else {
                mood = .racing
            }
            goat.update(x: xs[index], speed: abs(velocities[index]), dt: dt, time: elapsed, mood: mood)
        }

        updateCamera(stage: stage, targets: targets, elapsed: elapsed, celebration: celebration, dt: dt)
    }

    private func updateCamera(stage: Stage, targets: [Float], elapsed: Float, celebration: Float?, dt: Float) {
        var position: simd_float3
        var look: simd_float3
        var smoothTime: Float

        switch stage {
        case .lineup:
            // Slow push in on the field at the start line, with the lighthouse and ocean behind.
            let t = min(elapsed / 4.0, 1)
            let eased = t * t * (3 - 2 * t)
            position = simd_mix(simd_float3(14.5, 2.6, 9.5), simd_float3(11.0, 3.3, 6.8), simd_float3(repeating: eased))
            look = simd_float3(-0.8, 1.2, -0.8)
            smoothTime = 0.2

        case .racing, .finished:
            let leaderTarget = targets.max() ?? 0
            let closing = leaderTarget >= Float(config.furlongs - 2)
            finale += ((closing ? 1 : 0) - finale) * min(1, dt * 1.2)

            let leader = xs.max() ?? 0
            let last = xs.min() ?? 0
            // Three-quarter view from ahead of the pack, swinging side-on for the finish so the
            // market sits right behind the line.
            let yaw = 0.30 - 0.24 * finale
            let pitch: Float = 0.28
            let maxSpan = 19 - 4 * finale
            // Frame from the back marker to the leader's nose; near the end, keep the finish in shot.
            // If the field strings out past `maxSpan`, stay with the leaders.
            let leadEdge = leader + GoatNode.noseOffset + 1.4
            let right = leadEdge + (max(leadEdge, trackLength + 2.6) - leadEdge) * finale
            let left = max(last - 1.2, right - maxSpan)
            let span = max(right - left, 7.0)
            let distance = min(max(span * cos(yaw) / (2 * tanHalfHorizontalFOV * 0.88), 12.8), 26)
            look = simd_float3((left + right) / 2, 1.1, 0.5)
            position = look + distance * simd_float3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
            smoothTime = 0.75

            if case .finished(let winner) = stage, let celebration {
                // Drift round the winner with the market behind it.
                let angle = 1.12 + min(0.10 * celebration, 0.55)
                let goat = goats[winner].root.simdPosition
                look = simd_float3(goat.x + 0.2, 1.25, goat.z)
                position = look + simd_float3(5.6 * cos(angle), 0.9, 5.6 * sin(angle))
                smoothTime = 0.6
            }
        }

        if cameraPlaced {
            cameraPosition = Self.smoothDamp(cameraPosition, position, &cameraPositionVelocity, smoothTime: smoothTime, dt: dt)
            cameraLook = Self.smoothDamp(cameraLook, look, &cameraLookVelocity, smoothTime: smoothTime, dt: dt)
        } else {
            cameraPosition = position
            cameraLook = look
            cameraPlaced = true
        }
        cameraNode.simdPosition = cameraPosition
        cameraNode.simdLook(at: cameraLook)

        // Pins stay roughly the same size on screen however close the camera gets.
        for goat in goats {
            let distance = simd_distance(goat.root.simdPosition, cameraPosition)
            goat.markerScale = min(max(distance / 14, 0.5), 1.25)
        }
    }

    private func launchConfetti(overLane lane: Int) {
        let colors = Theme.goatColors.prefix(5).map { UIColor($0) } + [.white]
        let emitter = SCNNode()
        emitter.position = SCNVector3(trackLength + 2.2, 6.2, RaceLayout.laneZ(lane, of: config.goatCount))
        let image = SceneTextures.confettiPiece()
        for color in colors {
            let system = SCNParticleSystem()
            system.particleImage = image
            system.particleColor = color
            system.birthRate = 110
            system.emissionDuration = 2.4
            system.loops = false
            system.particleLifeSpan = 4.5
            system.particleSize = 0.11
            system.particleSizeVariation = 0.05
            system.emitterShape = SCNBox(width: 7, height: 0.2, length: 6, chamferRadius: 0)
            system.emittingDirection = SCNVector3(0, -1, 0)
            system.spreadingAngle = 60
            system.particleVelocity = 1.4
            system.particleVelocityVariation = 1.0
            system.acceleration = SCNVector3(0, -1.6, 0)
            system.particleAngleVariation = 180
            system.particleAngularVelocity = 220
            system.particleAngularVelocityVariation = 320
            system.isLightingEnabled = false
            system.blendMode = .alpha
            emitter.addParticleSystem(system)
        }
        scene.rootNode.addChildNode(emitter)
    }

    // MARK: Smoothing

    /// Critically damped spring: reaches the target without overshooting, in roughly `smoothTime`.
    private static func smoothDamp(_ current: Float, _ target: Float, _ velocity: inout Float, smoothTime: Float, dt: Float) -> Float {
        guard dt > 0 else { return current }
        let omega = 2 / max(0.0001, smoothTime)
        let x = omega * dt
        let decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
        let change = current - target
        let temp = (velocity + omega * change) * dt
        velocity = (velocity - omega * temp) * decay
        return target + (change + temp) * decay
    }

    private static func smoothDamp(_ current: simd_float3, _ target: simd_float3, _ velocity: inout simd_float3,
                                   smoothTime: Float, dt: Float) -> simd_float3 {
        simd_float3(smoothDamp(current.x, target.x, &velocity.x, smoothTime: smoothTime, dt: dt),
                    smoothDamp(current.y, target.y, &velocity.y, smoothTime: smoothTime, dt: dt),
                    smoothDamp(current.z, target.z, &velocity.z, smoothTime: smoothTime, dt: dt))
    }
}
