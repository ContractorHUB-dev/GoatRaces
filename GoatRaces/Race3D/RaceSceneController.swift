import SceneKit
import UIKit

/// Where things sit in the 3D scene. +X runs down the course, +Y is up, the camera stands on +Z.
enum RaceLayout {
    static let laneWidth: Float = 1.05
    /// Start line at x = 0, finish line here. Must match COURSE in Tools/blender/build_race_assets.py.
    static let courseLength: Float = 240

    static func laneZ(_ index: Int, of count: Int) -> Float {
        (Float(index) - Float(count - 1) / 2) * laneWidth
    }
}

/// Owns the SceneKit scene for one race and animates it.
///
/// The race itself is already decided (`RaceResult`); `RaceTimeline` turns it into continuous
/// running. Each frame this class asks the timeline where every goat is, gallops them there, and
/// keeps the camera on the pack. The SwiftUI overlay reads `snapshot()` to stay in step.
final class RaceSceneController: NSObject, SCNSceneRendererDelegate {
    /// What the overlay needs to know about the race right now.
    struct Snapshot {
        /// Seconds since the off.
        var elapsed = 0.0
        /// Each goat's distance from the start line, in scene units.
        var distances: [Double]
        /// 0 at the start, 1 when the winner crosses.
        var progress = 0.0
        var finished = false
    }

    let scene = SCNScene()
    let cameraNode = SCNNode()

    private let config: RaceConfig
    /// Where every goat is at every moment of this race. The caller's script is written from it.
    let timeline: RaceTimeline
    private let winner: Int
    private let lineup: [Goat]
    private let goats: [GoatNode]
    private let trackLength: Float
    private let tanHalfHorizontalFOV: Float
    private let sunNode = SCNNode()
    private let sunDirection = simd_normalize(simd_float3(-0.38, -1.0, -0.62))

    // Shared between the main thread and the render thread.
    private let lock = NSLock()
    private var racing = false
    private var rendered = false
    private var latest: Snapshot

    /// True once the first frame is on screen (shaders compiled, textures uploaded).
    var hasRenderedFirstFrame: Bool {
        lock.lock()
        defer { lock.unlock() }
        return rendered
    }

    // Render-thread state.
    private var xs: [Float]
    private var lastTime: TimeInterval?
    private var firstTime: TimeInterval?
    private var raceStart: TimeInterval?
    private var cameraPosition = simd_float3(13, 3, 10)
    private var cameraLook = simd_float3(0, 0.8, 0)
    private var cameraPositionVelocity = simd_float3(repeating: 0)
    private var cameraLookVelocity = simd_float3(repeating: 0)
    private var cameraPlaced = false
    private var previousTargetX: Float?
    private var targetSpeed: Float = 0

    /// The camera positions the race cuts between. All of them stay on the beach side of the
    /// course or over it, because that is the side the scenery was built to be seen from.
    private enum Shot: String {
        case wide        // three-quarter view of the whole pack, the street and shoreline behind
        case trackside   // low by the rail ahead of the leaders, the pack coming at the camera
        case chase       // behind and above, looking down the course at what's coming up
        case overhead    // high above the lanes: who is where, at a glance
        case leader      // close on whoever is in front
    }
    /// What is shown for how long (seconds), over and over. The race opens on the first entry, and
    /// always ends on the wide shot: it takes over as the leaders near the finish.
    private static let shotRotation: [(shot: Shot, seconds: Double)] = [
        (.wide, 9), (.trackside, 7), (.wide, 8), (.chase, 7), (.overhead, 7), (.wide, 8), (.leader, 5),
    ]
    private var activeShot = Shot.wide
    /// Debug builds: `-raceShot <name>` holds one shot for the whole race, to check its framing.
    private let debugShot: Shot? = {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "raceShot").flatMap(Shot.init(rawValue:))
        #else
        return nil
        #endif
    }()

    private static func scheduledShot(at raceTime: Double) -> Shot {
        let total = shotRotation.reduce(0) { $0 + $1.seconds }
        var t = raceTime.truncatingRemainder(dividingBy: total)
        for entry in shotRotation {
            if t < entry.seconds { return entry.shot }
            t -= entry.seconds
        }
        return .wide
    }
    private var crossedAt: TimeInterval?
    /// Debug builds: `-raceSkip <seconds>` starts the race that far in, to check a later stretch.
    private let debugSkip: Double = {
        #if DEBUG
        return UserDefaults.standard.double(forKey: "raceSkip")
        #else
        return 0
        #endif
    }()

    init(result: RaceResult, goats lineup: [Goat]) {
        config = result.config
        self.lineup = lineup
        trackLength = RaceLayout.courseLength
        let show = SettingsStore.shared.settings
        timeline = RaceTimeline(result: result, courseLength: Double(RaceLayout.courseLength),
                                seconds: show.rules.raceSeconds, comebackFinish: show.comebackFinish)
        winner = result.winnerIndex
        latest = Snapshot(distances: Array(repeating: 0, count: result.config.goatCount))
        xs = Array(repeating: -GoatNode.noseOffset, count: result.config.goatCount)

        let fieldOfView: Float = 44
        tanHalfHorizontalFOV = tan(fieldOfView * .pi / 360) * (16.0 / 9.0)

        let assets = RaceAssets.templates
        let lanes = result.config.goatCount
        goats = lineup.prefix(lanes).enumerated().map { index, goat in
            let node = GoatNode(goat: goat, laneIndex: index, template: assets.goat)
            node.root.position = SCNVector3(-GoatNode.noseOffset, 0, RaceLayout.laneZ(index, of: lanes))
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

    /// The countdown is over: they're off.
    func beginRace() {
        lock.lock()
        racing = true
        lock.unlock()
    }

    func snapshot() -> Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return latest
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
        // A fixed-size shadow box that travels down the course with the camera.
        sun.automaticallyAdjustsShadowProjection = false
        sun.orthographicScale = 40
        sun.zNear = 10
        sun.zFar = 260
        sunNode.light = sun
        // Sun ahead of the goats and on the camera's side, so faces and flanks are lit.
        let shadowCentre = simd_float3(0, 0, -9)
        sunNode.simdPosition = shadowCentre - sunDirection * 130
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
        let courseLength = CGFloat(trackLength) + 30   // room behind the start and past the post
        course.diffuse.contentsTransform = SCNMatrix4MakeScale(Float(courseLength) / 3, (halfWidth * 2 + 1.2) / 3, 1)
        course.diffuse.mipFilter = .linear
        _ = flat(width: courseLength, depth: CGFloat(halfWidth * 2 + 1.2), material: course, x: trackLength / 2 + 3, y: 0.012, z: 0)

        func line(alpha: CGFloat) -> SCNMaterial {
            let m = SCNMaterial.surface(UIColor(white: 1, alpha: 1), roughness: 1)
            m.transparency = alpha
            m.writesToDepthBuffer = false
            return m
        }
        let laneLine = line(alpha: 0.45)
        for i in 0...lanes {
            let z = -halfWidth + Float(i) * RaceLayout.laneWidth
            _ = flat(width: CGFloat(trackLength), depth: i == 0 || i == lanes ? 0.12 : 0.05, material: laneLine,
                     x: trackLength / 2, y: 0.02, z: z)
        }
        _ = flat(width: 0.16, depth: CGFloat(halfWidth * 2), material: line(alpha: 0.8), x: 0, y: 0.021, z: 0)

        // Numbered pads behind the start line, in each goat's colour.
        for (index, goat) in lineup.prefix(lanes).enumerated() {
            let pad = SCNMaterial.decal(SceneTextures.lanePad(goat.number, color: UIColor(goat.color)))
            _ = flat(width: 0.9, depth: 0.9, material: pad, x: -3.0, y: 0.024, z: RaceLayout.laneZ(index, of: lanes))
        }

        // Furlong poles along the far rope, counting down the furlongs left to run.
        for furlong in 1..<config.furlongs {
            let x = Float(furlong) * trackLength / Float(config.furlongs)
            let post = SCNCylinder(radius: 0.06, height: 2.0)
            post.materials = [SCNMaterial.surface(UIColor(white: 0.97, alpha: 1))]
            let postNode = SCNNode(geometry: post)
            postNode.position = SCNVector3(x, 1.0, -halfWidth - 0.9)
            scene.rootNode.addChildNode(postNode)
            let board = SCNPlane(width: 1.15, height: 1.15)
            board.materials = [SCNMaterial.surface(SceneTextures.furlongSign(config.furlongs - furlong), roughness: 0.8)]
            let boardNode = SCNNode(geometry: board)
            boardNode.position = SCNVector3(x, 2.4, -halfWidth - 0.84)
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
        func hang(_ image: UIImage, on anchor: String, in owner: SCNNode? = nil, width: CGFloat, height: CGFloat, glow: CGFloat) {
            guard let node = (owner ?? coast).childNode(withName: anchor, recursively: true) else { return }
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
        let seawallBanner = SceneTextures.venueBanner(title: Theme.eventName, subtitle: "Win a \(Theme.prizeHeadline)")
        for anchor in ["VenueSign", "VenueSign2"] {
            hang(seawallBanner, on: anchor, width: 8.6, height: 1.34, glow: 0.15)
        }
        // The buildings. The model holds one of each kind at its origin; a copy of whatever the
        // Back Office has put on each spot is stood there, with its sign lettered for that spot.
        let settings = SettingsStore.shared.settings
        var models: [String: SCNNode] = [:]
        var street: SCNNode?
        for id in Scenery.kinds.map(\.id) + [Scenery.deck] {
            guard let model = coast.childNode(withName: "Kind" + id, recursively: true) else { continue }
            street = street ?? model.parent
            model.removeFromParentNode()
            models[id] = model
        }
        for spot in Scenery.spots {
            guard let kind = Scenery.kind(at: spot, in: settings), let model = models[kind.id] else { continue }
            var standing = [model.clone()]
            if spot.ground == .water, kind.id != "BeachBar", let deck = models[Scenery.deck] {
                standing.append(deck.clone())   // the beach bar brings its own stilts
            }
            for node in standing {
                node.position = SCNVector3(Float(spot.x), Float(spot.y), Float(spot.z))
                street?.addChildNode(node)
            }
            if kind.id == Scenery.market {
                hang(SceneTextures.logoTexture(), on: "MarketLogoSign", in: standing[0], width: 2.84, height: 2.84, glow: 0.45)
                hang(SceneTextures.marketBandSign(Theme.venueName), on: "MarketBandSign", in: standing[0], width: 5.5, height: 0.79, glow: 0.3)
            } else if let lettering = Scenery.lettering(at: spot, in: settings) {
                let sign = SceneTextures.placeSign(for: kind, lettering: lettering)
                hang(SceneTextures.placeSign(sign), on: kind.id + "Sign", in: standing[0], width: sign.width,
                     height: sign.width * SceneTextures.placeSignAspect, glow: sign.glow)
            }
        }

        // Ambient life. Positions and axes are in asset space: +Y is away from the camera, +Z is up.
        if let ferry = coast.childNode(withName: "Ferry", recursively: true) {
            ferry.position = SCNVector3(-170, 165, 0)
            ferry.runAction(.moveBy(x: 150, y: 0, z: 0, duration: 110))
        }
        if let gulls = coast.childNode(withName: "Gulls", recursively: true) {
            gulls.position = SCNVector3(-20, 36, 17)
            gulls.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: 2 * .pi, duration: 24)))
            // A second flock further down the beach.
            let more = gulls.clone()
            more.position = SCNVector3(70, 34, 19)
            more.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: -2 * .pi, duration: 31)))
            gulls.parent?.addChildNode(more)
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
        let frame = max(time - (lastTime ?? time), 0)
        let dt = Float(min(frame, 0.05))
        lastTime = time
        let elapsed = Float(time - start)

        lock.lock()
        let racing = self.racing
        lock.unlock()

        var raceTime = 0.0
        if racing {
            let began = raceStart ?? time
            raceStart = began
            raceTime = time - began + debugSkip
        }
        let distances = timeline.distances(at: raceTime)
        let finished = racing && raceTime >= timeline.duration
        if finished, crossedAt == nil, let raceStart {
            crossedAt = raceStart + timeline.duration - debugSkip
            launchConfetti(overLane: winner)
        }
        let celebration = crossedAt.map { Float(time - $0) }

        for (index, goat) in goats.enumerated() {
            let x = Float(distances[index]) - GoatNode.noseOffset
            let speed = frame > 0 ? max(0, (x - xs[index]) / Float(frame)) : 0
            xs[index] = x
            let mood: GoatNode.Mood
            if index == winner, let celebration {
                mood = .celebrating(elapsed: celebration)
            } else {
                mood = .racing
            }
            goat.update(x: x, speed: speed, dt: dt, time: elapsed, mood: mood)
        }

        lock.lock()
        latest = Snapshot(elapsed: raceTime, distances: distances, progress: timeline.progress(at: raceTime), finished: finished)
        lock.unlock()

        updateCamera(racing: racing, raceTime: raceTime, elapsed: elapsed, celebration: celebration, dt: dt)

        // Keep the shadow box centred on what the camera is looking at.
        sunNode.simdPosition = simd_float3(cameraLook.x, 0, -9) - sunDirection * 130
    }

    private func updateCamera(racing: Bool, raceTime: Double, elapsed: Float, celebration: Float?, dt: Float) {
        var position: simd_float3
        var look: simd_float3
        var smoothTime: Float
        /// A change of shot is a cut, as on television: the camera jumps, it does not fly across.
        var cut = false

        if !racing {
            // Slow push in on the field at the start line, with the lighthouse and ocean behind.
            let t = min(elapsed / 4.0, 1)
            let eased = t * t * (3 - 2 * t)
            position = simd_mix(simd_float3(14.5, 2.6, 9.5), simd_float3(11.0, 3.3, 6.8), simd_float3(repeating: eased))
            look = simd_float3(-0.8, 1.2, -0.8)
            smoothTime = 0.2
        } else if let celebration {
            // Drift round the winner with the market behind it.
            let angle = 1.12 + min(0.10 * celebration, 0.55)
            let goat = goats[winner].root.simdPosition
            look = simd_float3(goat.x + 0.2, 1.4, goat.z)
            position = look + simd_float3(7.2 * cos(angle), 1.5, 7.2 * sin(angle))
            smoothTime = 0.6
            previousTargetX = nil
        } else {
            let leader = xs.max() ?? 0
            let last = xs.min() ?? 0
            let leadEdge = leader + GoatNode.noseOffset + 1.4
            // Over the last stretch, swing side-on and bring the finish line into shot so the
            // market sits right behind it.
            let approach = min(max((leadEdge - (trackLength - 36)) / 20, 0), 1)
            let finale = approach * approach * (3 - 2 * approach)
            let maxSpan = 24 - 4 * finale
            // Frame from the back marker to the leader's nose. If the field strings out past
            // `maxSpan`, stay with the leaders.
            let right = leadEdge + (max(leadEdge, trackLength + 2.6) - leadEdge) * finale
            let left = max(last - 1.2, right - maxSpan)
            let span = max(right - left, 7.0)

            // Which shot: the rotation, except that the run to the line is always the wide shot.
            let shot = approach > 0 ? Shot.wide : (debugShot ?? Self.scheduledShot(at: raceTime))
            if shot != activeShot {
                activeShot = shot
                cut = true
                previousTargetX = nil   // the aim point jumps with the cut; that is not the pack's speed
            }

            // A field of more than eight is wider on the near side and has a taller running order
            // under it: every shot moves that way, so the nearest lanes stay clear of the panels.
            let wider = Float(max(0, config.goatCount - 8)) * RaceLayout.laneWidth / 2

            switch shot {
            case .wide:
                // Three-quarter view from ahead of the pack. The pack fills about two thirds of the
                // width, with the shoreline and the street behind it in view. Aim a little past the
                // course so the buildings clear the header.
                let yaw = 0.30 - 0.24 * finale
                let pitch: Float = 0.22
                let distance = min(max(span * cos(yaw) / (2 * tanHalfHorizontalFOV * 0.64), 20), 34) + wider * 1.5
                look = simd_float3((left + right) / 2, 1.9 - wider * 0.5, -1.5 + wider * 1.2)
                position = look + distance * simd_float3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
                smoothTime = 0.75
            case .trackside:
                // Down low by the near rail, ahead of the leaders: they come at the camera, the
                // stragglers strung out behind them.
                look = simd_float3(max((leader + last) / 2, leader - 6), 2.3 - wider * 0.5, -0.6 + wider * 0.6)
                position = simd_float3(leadEdge + 12, 1.5 + wider * 0.4, 7.0 + wider * 1.7)
                smoothTime = 0.5
            case .chase:
                // Behind and above the back of the field, looking down the course.
                // Aimed below the track so the pack sits mid-screen, clear of the standings.
                let back = max(last, leader - 20)
                look = simd_float3(leader + 3, -3.0 - wider * 1.2, -0.8 + wider * 0.5)
                position = simd_float3(back - 15, 8.6 + wider * 0.6, 5.6 + wider)
                smoothTime = 0.5
            case .overhead:
                // High over the lanes, tipped a little from the beach side so the goats read as goats.
                let height = min(max(span * 0.85, 20), 28) + wider * 2
                look = simd_float3((left + right) / 2, 0, 1.1 + wider)
                position = simd_float3(look.x - 1.0, height, 0.5 * height + 1.6)
                smoothTime = 0.6
            case .leader:
                // Close on whoever is in front, from just ahead of them.
                let front = goats[xs.indices.max(by: { xs[$0] < xs[$1] }) ?? 0].root.simdPosition
                look = simd_float3(front.x - 0.6, 1.9, front.z - 0.4)
                position = look + simd_float3(6.4, 0.9, 8.6)
                smoothTime = 0.45
            }

            // The smoothing below trails a moving target; lead it by the distance it would lag.
            if let previousTargetX, dt > 0 {
                targetSpeed += ((look.x - previousTargetX) / dt - targetSpeed) * min(1, dt * 3)
            }
            previousTargetX = look.x
            if cut {
                // Land exactly on the new framing, already moving with the pack.
                cameraPosition = position
                cameraLook = look
                cameraPositionVelocity = simd_float3(targetSpeed, 0, 0)
                cameraLookVelocity = simd_float3(targetSpeed, 0, 0)
            }
            let lead = targetSpeed * smoothTime
            look.x += lead
            position.x += lead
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
        // Name the up direction: without it SceneKit turns the camera the shortest way from where
        // it was pointing, and a cut to a very different angle leaves the horizon tilted.
        cameraNode.simdLook(at: cameraLook, up: simd_float3(0, 1, 0), localFront: simd_float3(0, 0, -1))

        // Pins stay roughly the same size on screen however close the camera gets.
        for goat in goats {
            let distance = simd_distance(goat.root.simdPosition, cameraPosition)
            goat.markerScale = min(max(distance / 15, 0.5), 1.7)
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
