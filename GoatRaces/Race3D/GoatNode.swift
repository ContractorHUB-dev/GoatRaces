import SceneKit
import UIKit

/// One racing goat: a clone of the `Goat.usdz` rig, re-tinted and animated procedurally.
///
/// The rig is a hierarchy of rigid parts whose origins sit on the joints. Joint rotations below
/// are in *asset space* (Blender's): +X forward, +Y to the goat's left, +Z up. So a leg swings
/// about Y, the head turns about Z, and positive Y-rotation tips +Z towards +X.
final class GoatNode {
    enum Mood {
        case racing
        case celebrating(elapsed: Float)
    }

    /// Scene-space node: position.x is distance down the track, position.z is the lane.
    let root = SCNNode()

    /// Distance from the rig origin to the tip of the nose, used to line noses up on the start line.
    static let noseOffset: Float = 1.03

    private let body: SCNNode
    private let torso: SCNNode
    private let neck: SCNNode
    private let head: SCNNode
    private let tail: SCNNode
    private let earL: SCNNode
    private let earR: SCNNode
    private let marker: SCNNode
    private let dust = SCNParticleSystem()

    private struct Leg {
        let hip: SCNNode
        let shin: SCNNode
        let isFront: Bool
        let phase: Float
    }
    private let legs: [Leg]

    /// How a goat carries itself. The dice still decide the race; this is only body language.
    private struct Style {
        var lift: Float = 1        // bounce
        var cadence: Float = 1     // steps per stride of ground covered
        var swing: Float = 1       // leg reach
        var neck: Float = 1        // how far the neck stretches forward at a gallop
        var noseUp: Float = 0      // head held high (radians)
        var chest: Float = 0       // leaning back, chest out (radians)
        var weave: Float = 0       // wandering across the lane (scene units)
        var scan: Float = 0        // looking around while running (radians)
        var sway: Float = 0        // rolling from side to side (radians)
        var stumbles = false

        static func of(_ gait: GoatCharacter.Gait) -> Style {
            switch gait {
            case .bumbling: return Style(lift: 1.15, weave: 0.24, scan: 0.55, sway: 0.05, stumbles: true)   // all over the place
            case .prancing: return Style(lift: 1.7, cadence: 0.85, neck: 0.35, noseUp: 0.12, chest: 0.07)   // prancing, very pleased with himself
            case .mellow: return Style(lift: 1.2, cadence: 0.9, sway: 0.09)                                 // loose and easy
            case .prissy: return Style(lift: 0.7, cadence: 1.4, swing: 0.6, neck: 0.3, noseUp: 0.42)        // small sharp steps, nose in the air
            case .efficient: return Style(lift: 0.55, swing: 1.1)                                               // no wasted motion
            case .careful: return Style(lift: 0.8, sway: 0.03)                                               // careful: passengers aboard
            case .plain: return Style()
            }
        }
    }
    private let style: Style
    private var laneZ: Float?

    private let seed: Float
    private var stride: Float = 0
    private var run: Float = 0
    private let groundShadow: SCNNode
    /// Set each frame by the scene so the pin keeps a steady size on screen as the camera moves.
    var markerScale: Float = 1

    private struct Coat {
        let fur: UIColor
        let light: UIColor
        let horn: UIColor
    }

    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> UIColor {
        UIColor(red: r, green: g, blue: b, alpha: 1)
    }

    /// Coat per lane, chosen to contrast with that goat's blanket colour.
    private static let coats: [Coat] = [
        Coat(fur: rgb(0.96, 0.95, 0.91), light: rgb(1.00, 1.00, 0.98), horn: rgb(0.85, 0.78, 0.63)),
        Coat(fur: rgb(0.27, 0.26, 0.28), light: rgb(0.58, 0.56, 0.55), horn: rgb(0.86, 0.80, 0.68)),
        Coat(fur: rgb(0.44, 0.28, 0.18), light: rgb(0.88, 0.78, 0.64), horn: rgb(0.24, 0.20, 0.18)),
        Coat(fur: rgb(0.94, 0.84, 0.66), light: rgb(1.00, 0.97, 0.90), horn: rgb(0.45, 0.36, 0.28)),
        Coat(fur: rgb(0.72, 0.73, 0.76), light: rgb(0.94, 0.94, 0.95), horn: rgb(0.30, 0.28, 0.28)),
        Coat(fur: rgb(0.97, 0.96, 0.93), light: rgb(1.00, 1.00, 1.00), horn: rgb(0.32, 0.26, 0.22)),
        Coat(fur: rgb(0.80, 0.60, 0.40), light: rgb(0.97, 0.90, 0.78), horn: rgb(0.86, 0.80, 0.66)),
        Coat(fur: rgb(0.97, 0.93, 0.84), light: rgb(1.00, 0.99, 0.95), horn: rgb(0.50, 0.40, 0.30)),
    ]

    init(goat: Goat, laneIndex: Int, template: SCNNode) {
        let rig = template.clone()
        root.addChildNode(rig)
        root.name = "goat-\(goat.number)"
        seed = Float(laneIndex) * 1.713 + 0.4
        style = Style.of(goat.character.gait)

        func part(_ name: String) -> SCNNode {
            rig.childNode(withName: name, recursively: true) ?? SCNNode()
        }
        body = part("Body")
        torso = part("Torso")
        neck = part("Neck")
        head = part("Head")
        tail = part("Tail")
        earL = part("EarL")
        earR = part("EarR")
        legs = [
            Leg(hip: part("LegFL"), shin: part("ShinFL"), isFront: true, phase: 0.0),
            Leg(hip: part("LegFR"), shin: part("ShinFR"), isFront: true, phase: 0.65),
            Leg(hip: part("LegBL"), shin: part("ShinBL"), isFront: false, phase: .pi + 0.25),
            Leg(hip: part("LegBR"), shin: part("ShinBR"), isFront: false, phase: .pi + 0.90),
        ]

        let color = UIColor(goat.color)
        let coat = Self.coats[laneIndex % Self.coats.count]
        Self.tint(rig, coat: coat, blanket: color)

        // Number on both flanks of the blanket. Columns are the plane's x / y / normal in asset space.
        let decal = SCNMaterial.decal(SceneTextures.blanketNumber(goat.number))
        let flanks: [(String, simd_float3, simd_float3)] = [
            ("NumberL", simd_float3(-1, 0, 0), simd_float3(0, 1, 0)),
            ("NumberR", simd_float3(1, 0, 0), simd_float3(0, -1, 0)),
        ]
        for (anchorName, right, normal) in flanks {
            let plane = SCNPlane(width: 0.36, height: 0.36)
            plane.materials = [decal]
            let node = SCNNode(geometry: plane)
            node.castsShadow = false
            node.simdTransform = simd_float4x4(columns: (
                simd_float4(right, 0), simd_float4(0, 0, 1, 0), simd_float4(normal, 0), simd_float4(0, 0, 0, 1)))
            part(anchorName).addChildNode(node)
        }

        // Soft contact shadow, so the goat sits on the sand even where the sun shadow is faint.
        let blob = SCNPlane(width: 2.1, height: 1.05)
        let blobMaterial = SCNMaterial.decal(SceneTextures.contactShadow(), lit: false)
        blob.materials = [blobMaterial]
        groundShadow = SCNNode(geometry: blob)
        groundShadow.eulerAngles.x = -.pi / 2
        groundShadow.position = SCNVector3(0.05, 0.03, 0)
        groundShadow.opacity = 0.5
        groundShadow.castsShadow = false
        groundShadow.renderingOrder = 2
        root.addChildNode(groundShadow)

        // Floating pin so each goat can be picked out from across the room.
        let pin = SCNPlane(width: 0.66, height: 0.825)
        pin.materials = [SCNMaterial.decal(SceneTextures.numberPin(goat.number, color: color), lit: false)]
        marker = SCNNode(geometry: pin)
        marker.castsShadow = false
        marker.renderingOrder = 10
        marker.constraints = [SCNBillboardConstraint()]
        marker.position = SCNVector3(0.15, 2.45, 0)
        root.addChildNode(marker)

        // Sand kicked up by the hooves.
        dust.particleImage = SceneTextures.softDot()
        dust.birthRate = 0
        dust.particleLifeSpan = 0.75
        dust.particleLifeSpanVariation = 0.25
        dust.particleSize = 0.2
        dust.particleSizeVariation = 0.1
        dust.particleColor = UIColor(red: 0.95, green: 0.86, blue: 0.66, alpha: 0.6)
        dust.emittingDirection = SCNVector3(-0.7, 1, 0)
        dust.spreadingAngle = 38
        dust.particleVelocity = 1.5
        dust.particleVelocityVariation = 0.8
        dust.acceleration = SCNVector3(0, -1.2, 0)
        dust.blendMode = .alpha
        dust.isLightingEnabled = false
        dust.emitterShape = SCNBox(width: 0.5, height: 0.05, length: 0.4, chamferRadius: 0)
        let fade = CAKeyframeAnimation()
        fade.values = [0.0, 0.7, 0.0]
        fade.keyTimes = [0, 0.15, 1]
        let grow = CABasicAnimation()
        grow.fromValue = 0.14
        grow.toValue = 0.5
        dust.propertyControllers = [
            .opacity: SCNParticlePropertyController(animation: fade),
            .size: SCNParticlePropertyController(animation: grow),
        ]
        let emitter = SCNNode()
        emitter.position = SCNVector3(-0.35, 0.06, 0)
        emitter.addParticleSystem(dust)
        root.addChildNode(emitter)

        dress(in: goat.character.costume)
    }

    // MARK: Costume

    private static let headOrigin = simd_float3(0.56, 0, 1.18)   // joint positions in the rig, asset space
    private static let neckOrigin = simd_float3(0.36, 0, 0.86)

    /// What each character wears. Everything is placed in asset space (+X forward, +Z up; the
    /// camera sees the goat's right side, -Y) and parented to the part it should move with.
    private func dress(in costume: GoatCharacter.Costume) {
        func paint(_ color: UIColor, roughness: CGFloat = 0.6, metal: CGFloat = 0) -> SCNMaterial {
            let m = SCNMaterial.surface(color, roughness: roughness)
            m.metalness.contents = metal
            return m
        }
        /// An asset-aligned group at an asset-space point, under a rig part whose joint is at `origin`.
        func group(on part: SCNNode, at point: simd_float3, origin: simd_float3 = .zero, pitch: Float = 0, yaw: Float = 0) -> SCNNode {
            let node = SCNNode()
            node.simdPosition = point - origin
            node.simdEulerAngles = simd_float3(0, pitch, yaw)
            part.addChildNode(node)
            return node
        }
        /// Adds a SceneKit primitive (modelled Y-up) so that it stands along the group's +Z.
        @discardableResult
        func add(_ geometry: SCNGeometry, _ material: SCNMaterial, to group: SCNNode, at point: simd_float3 = .zero,
                 scale: simd_float3 = simd_float3(repeating: 1)) -> SCNNode {
            geometry.materials = [material]
            let node = SCNNode(geometry: geometry)
            node.eulerAngles.x = .pi / 2
            node.simdScale = scale
            node.simdPosition = point
            group.addChildNode(node)
            return node
        }

        switch costume {
        case .trafficCone:
            // A traffic cone, jammed on over the horns.
            let orange = paint(UIColor(red: 1.0, green: 0.42, blue: 0.05, alpha: 1), roughness: 0.5)
            let cone = group(on: head, at: simd_float3(0.63, 0, 1.41), origin: Self.headOrigin, pitch: -0.16)
            add(SCNBox(width: 0.36, height: 0.025, length: 0.36, chamferRadius: 0.01), orange, to: cone, at: simd_float3(0, 0, 0.012))
            add(SCNCone(topRadius: 0.03, bottomRadius: 0.155, height: 0.46), orange, to: cone, at: simd_float3(0, 0, 0.25))
            add(SCNTube(innerRadius: 0.07, outerRadius: 0.103, height: 0.08), paint(.white, roughness: 0.4), to: cone, at: simd_float3(0, 0, 0.24))
            // And a sign on his backside that he does not know about.
            let sign = SCNPlane(width: 0.34, height: 0.22)
            sign.materials = [SCNMaterial.decal(SceneTextures.kickMeSign())]
            let signNode = SCNNode(geometry: sign)
            signNode.castsShadow = false
            let tilt: Float = 0.12
            signNode.simdTransform = simd_float4x4(columns: (
                simd_float4(cos(tilt), 0, sin(tilt), 0), simd_float4(-sin(tilt), 0, cos(tilt), 0),
                simd_float4(0, -1, 0, 0), simd_float4(-0.40, -0.275, 0.84, 1)))
            body.addChildNode(signNode)

        case .crown:
            // The boss wears a crown.
            let gold = paint(UIColor(red: 0.98, green: 0.76, blue: 0.22, alpha: 1), roughness: 0.3, metal: 0.85)
            let crown = group(on: head, at: simd_float3(0.61, 0, 1.43), origin: Self.headOrigin, pitch: -0.1)
            add(SCNTube(innerRadius: 0.145, outerRadius: 0.165, height: 0.09), gold, to: crown, at: simd_float3(0, 0, 0.045))
            for k in 0..<8 {
                let a = Float(k) / 8 * 2 * .pi
                add(SCNCone(topRadius: 0, bottomRadius: 0.036, height: 0.11), gold, to: crown,
                    at: simd_float3(0.155 * cos(a), 0.155 * sin(a), 0.145))
                add(SCNSphere(radius: 0.022), paint(UIColor(red: 0.85, green: 0.1, blue: 0.15, alpha: 1), roughness: 0.2), to: crown,
                    at: simd_float3(0.168 * cos(a + .pi / 8), 0.168 * sin(a + .pi / 8), 0.045))
            }

        case .surfboard:
            // Surfboard on the roof rack, fin up.
            let rack = group(on: body, at: simd_float3(-0.05, 0, 1.2), pitch: -0.05)
            let board = paint(UIColor(red: 0.16, green: 0.74, blue: 0.72, alpha: 1), roughness: 0.35)
            add(SCNSphere(radius: 1), board, to: rack, scale: simd_float3(0.52, 0.03, 0.17))
            add(SCNBox(width: 0.92, height: 0.008, length: 0.035, chamferRadius: 0), paint(.white, roughness: 0.4), to: rack, at: simd_float3(0, 0, 0.028))
            add(SCNBox(width: 0.11, height: 0.1, length: 0.014, chamferRadius: 0.004), paint(.white, roughness: 0.4), to: rack, at: simd_float3(-0.36, 0, 0.07))
            for x in [Float(-0.2), 0.22] {
                add(SCNBox(width: 0.035, height: 0.16, length: 0.3, chamferRadius: 0.01), paint(UIColor(white: 0.2, alpha: 1)), to: rack, at: simd_float3(x, 0, -0.09))
            }

        case .pearls:
            // Pearls.
            let pearl = paint(UIColor(red: 1.0, green: 0.98, blue: 0.94, alpha: 1), roughness: 0.2)
            let centre = simd_float3(0.478, 0, 1.04)
            let axis = simd_normalize(simd_float3(0.10, 0, 0.17))
            let across = simd_float3(0, 1, 0)
            let around = simd_cross(across, axis)
            let necklace = group(on: neck, at: centre, origin: Self.neckOrigin)
            for k in 0..<16 {
                let a = Float(k) / 16 * 2 * .pi
                add(SCNSphere(radius: 0.031), pearl, to: necklace, at: across * (0.148 * cos(a)) + around * (0.162 * sin(a)))
            }

        case .laptop:
            // Glasses, and the laptop she is running the race from.
            let frame = paint(UIColor(white: 0.05, alpha: 1), roughness: 0.4)
            for side in [Float(1), -1] {
                let eye = simd_float3(0.745, side * 0.132, 1.285)
                let look = simd_normalize(simd_float3(0.62, side * 0.78, 0.06))
                let ring = SCNTorus(ringRadius: 0.088, pipeRadius: 0.016)
                ring.materials = [frame]
                let node = SCNNode(geometry: ring)
                node.simdOrientation = simd_quatf(from: simd_float3(0, 1, 0), to: look)
                node.simdPosition = eye + look * 0.058 - Self.headOrigin
                head.addChildNode(node)
            }
            let bridge = SCNCylinder(radius: 0.013, height: 0.25)   // a cylinder's axis is its Y, which is across the face
            bridge.materials = [frame]
            let bridgeNode = SCNNode(geometry: bridge)
            bridgeNode.simdPosition = simd_float3(0.845, 0, 1.3) - Self.headOrigin
            head.addChildNode(bridgeNode)

            let laptop = group(on: body, at: simd_float3(-0.04, 0.02, 1.035))
            let shell = paint(UIColor(white: 0.75, alpha: 1), roughness: 0.35, metal: 0.6)
            add(SCNBox(width: 0.34, height: 0.022, length: 0.24, chamferRadius: 0.006), shell, to: laptop, at: simd_float3(0, 0, 0.011))
            let screen = SCNMaterial.surface(SceneTextures.laptopScreen(), roughness: 0.3)
            screen.emission.contents = SceneTextures.laptopScreen()
            screen.emission.intensity = 0.9
            let lid = SCNBox(width: 0.34, height: 0.23, length: 0.014, chamferRadius: 0.006)
            let lidNode = add(lid, shell, to: laptop, at: simd_float3(0, 0.135, 0.12))
            lid.materials = [screen, shell, shell, shell, shell, shell]   // the face towards the camera side
            lidNode.eulerAngles.x = .pi / 2 + 0.22

        case .cats:
            // The cats come too.
            func cat(_ color: UIColor) -> SCNNode {
                let fur = paint(color, roughness: 0.9)
                let node = SCNNode()
                add(SCNSphere(radius: 0.085), fur, to: node, at: simd_float3(0, 0, 0.075), scale: simd_float3(1.35, 0.95, 0.95))
                add(SCNSphere(radius: 0.062), fur, to: node, at: simd_float3(0.11, 0, 0.165))
                for side in [Float(1), -1] {
                    add(SCNCone(topRadius: 0, bottomRadius: 0.024, height: 0.05), fur, to: node, at: simd_float3(0.112, side * 0.036, 0.228))
                    add(SCNSphere(radius: 0.012), paint(UIColor(red: 0.6, green: 0.9, blue: 0.3, alpha: 1), roughness: 0.2), to: node,
                        at: simd_float3(0.162, side * 0.024, 0.175))
                }
                let tail = add(SCNCapsule(capRadius: 0.015, height: 0.2), fur, to: node, at: simd_float3(-0.13, 0, 0.16))
                tail.eulerAngles.z = -0.5
                return node
            }
            let ginger = cat(UIColor(red: 0.93, green: 0.55, blue: 0.16, alpha: 1))
            ginger.simdPosition = simd_float3(0.02, 0, 1.03)
            body.addChildNode(ginger)
            let grey = cat(UIColor(white: 0.5, alpha: 1))            // facing backwards, as it prefers
            grey.simdPosition = simd_float3(-0.33, 0, 1.0)
            grey.simdEulerAngles = simd_float3(0, 0, .pi)
            body.addChildNode(grey)
            let black = cat(UIColor(white: 0.1, alpha: 1))           // on her head, slightly sideways
            black.simdPosition = simd_float3(0.6, 0, 1.44) - Self.headOrigin
            black.simdScale = simd_float3(repeating: 0.72)
            black.simdEulerAngles = simd_float3(0, 0, 0.5)
            head.addChildNode(black)

        case .none:
            break
        }
    }

    /// Geometry is shared between clones, so give this goat its own copies before recolouring.
    private static func tint(_ rig: SCNNode, coat: Coat, blanket: UIColor) {
        rig.enumerateHierarchy { node, _ in
            guard let shared = node.geometry, let geometry = shared.copy() as? SCNGeometry else { return }
            geometry.materials = shared.materials.map { original in
                guard let material = original.copy() as? SCNMaterial else { return original }
                switch material.name {
                case "Fur": material.diffuse.contents = coat.fur
                case "FurLight": material.diffuse.contents = coat.light
                case "Horn": material.diffuse.contents = coat.horn
                case "Blanket": material.diffuse.contents = blanket
                default: break
                }
                return material
            }
            node.geometry = geometry
        }
    }

    /// Called once per frame on the render thread.
    func update(x: Float, speed: Float, dt: Float, time: Float, mood: Mood) {
        root.simdPosition.x = x

        let wanted = min(1, speed / 3.0)
        run += (wanted - run) * min(1, dt * 9)
        stride += min(speed * 3.6, 19) * style.cadence * dt
        let idle = 1 - run

        var lift = run * 0.09 * style.lift * max(0, sin(stride + 0.6))
        var pitchUp = run * (0.07 * sin(stride + 2.2) + style.chest)
        var headYaw = idle * (-0.22 + 0.42 * sin(time * 0.55 + seed * 2.3)) + run * style.scan * sin(time * 1.5 + seed)
        var roll = run * style.sway * sin(stride * 0.5)
        var wander: Float = 0
        var heading: Float = 0
        if style.weave > 0 {
            wander = run * style.weave * (sin(time * 0.9 + seed) + 0.45 * sin(time * 2.1 + seed * 3))
            heading = -run * style.weave * 0.55 * (cos(time * 0.9 + seed) + cos(time * 2.1 + seed * 3))
        }
        if style.stumbles {
            // Every few seconds: a face-plant that somehow costs no ground.
            let phase = (time + seed * 2).truncatingRemainder(dividingBy: 5.5)
            if phase < 0.6 {
                let trip = sin(.pi * phase / 0.6) * run
                pitchUp -= 0.34 * trip
                lift *= 1 - trip
            }
        }
        var celebration: Float?
        if case .celebrating(let elapsed) = mood {
            let hop = abs(sin(elapsed * 5.5))
            lift = 0.10 + 0.40 * hop
            pitchUp = 0.26 + 0.12 * hop
            headYaw = -0.55
            roll = 0
            heading = 0
            celebration = elapsed
        }
        let lane = laneZ ?? root.simdPosition.z
        laneZ = lane
        root.simdPosition.z = lane + wander
        root.eulerAngles.y = heading

        for leg in legs {
            let p = stride + leg.phase
            // Forward-positive angles; the lower leg tucks while the leg swings forward.
            var hip = run * 0.9 * style.swing * sin(p)
            var knee = run * (leg.isFront ? -1.15 : 0.95) * max(0, cos(p))
            if let elapsed = celebration {
                if leg.isFront {
                    hip = 0.85 + 0.35 * sin(elapsed * 14 + leg.phase)
                    knee = -0.9
                } else {
                    hip = -pitchUp
                    knee = 0
                }
            }
            leg.hip.eulerAngles.y = -hip
            leg.shin.eulerAngles.y = -knee
        }

        body.position.z = lift
        body.eulerAngles = SCNVector3(roll, -pitchUp, 0)

        let breath = sin(time * 2.1 + seed)
        torso.scale = SCNVector3(1, 1 + 0.012 * breath * idle, 1 + 0.014 * breath * idle)
        neck.eulerAngles.y = run * 0.34 * style.neck + run * 0.07 * sin(stride + 1.0) + idle * 0.03 * breath
        head.eulerAngles = SCNVector3(0, -run * 0.24 * style.neck - style.noseUp + run * 0.05 * sin(stride + 2.4), headYaw)

        let flick = max(0, sin(time * 1.3 + seed * 4) - 0.94) * 9
        let flap = run * (0.4 + 0.25 * sin(stride * 2 + 1))
        earL.eulerAngles = SCNVector3(-(0.04 + flick) - run * 0.1, 0, flap)
        earR.eulerAngles = SCNVector3(0.04 + flick + run * 0.1, 0, -flap)

        let wag = max(0, sin(time * 0.8 + seed * 2)) * idle
        tail.eulerAngles = SCNVector3(0.5 * wag * sin(time * 9 + seed), run * 0.5, 0)

        dust.birthRate = run > 0.35 ? CGFloat(run) * 60 : 0

        let scale = markerScale
        groundShadow.opacity = CGFloat(0.5 * (1 - min(lift * 1.3, 0.6)))
        marker.scale = SCNVector3(scale, scale, scale)
        marker.position.y = 2.45 + lift
    }
}
