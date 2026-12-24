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

    private let seed: Float
    private var stride: Float = 0
    private var run: Float = 0
    private var markerPulse: Float = 0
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

    func pulseMarker() {
        markerPulse = 1
    }

    /// Called once per frame on the render thread.
    func update(x: Float, speed: Float, dt: Float, time: Float, mood: Mood) {
        root.simdPosition.x = x

        let wanted = min(1, speed / 3.0)
        run += (wanted - run) * min(1, dt * 9)
        stride += min(speed * 3.6, 19) * dt
        let idle = 1 - run

        var lift = run * 0.09 * max(0, sin(stride + 0.6))
        var pitchUp = run * 0.07 * sin(stride + 2.2)
        var headYaw = idle * (-0.22 + 0.42 * sin(time * 0.55 + seed * 2.3))
        var celebration: Float?
        if case .celebrating(let elapsed) = mood {
            let hop = abs(sin(elapsed * 5.5))
            lift = 0.10 + 0.40 * hop
            pitchUp = 0.26 + 0.12 * hop
            headYaw = -0.55
            celebration = elapsed
        }

        for leg in legs {
            let p = stride + leg.phase
            // Forward-positive angles; the lower leg tucks while the leg swings forward.
            var hip = run * 0.9 * sin(p)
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
        body.eulerAngles.y = -pitchUp

        let breath = sin(time * 2.1 + seed)
        torso.scale = SCNVector3(1, 1 + 0.012 * breath * idle, 1 + 0.014 * breath * idle)
        neck.eulerAngles.y = run * 0.34 + run * 0.07 * sin(stride + 1.0) + idle * 0.03 * breath
        head.eulerAngles = SCNVector3(0, -run * 0.24 + run * 0.05 * sin(stride + 2.4), headYaw)

        let flick = max(0, sin(time * 1.3 + seed * 4) - 0.94) * 9
        let flap = run * (0.4 + 0.25 * sin(stride * 2 + 1))
        earL.eulerAngles = SCNVector3(-(0.04 + flick) - run * 0.1, 0, flap)
        earR.eulerAngles = SCNVector3(0.04 + flick + run * 0.1, 0, -flap)

        let wag = max(0, sin(time * 0.8 + seed * 2)) * idle
        tail.eulerAngles = SCNVector3(0.5 * wag * sin(time * 9 + seed), run * 0.5, 0)

        dust.birthRate = run > 0.35 ? CGFloat(run) * 60 : 0

        markerPulse = max(0, markerPulse - dt * 2.4)
        let scale = (1 + 0.5 * markerPulse) * markerScale
        groundShadow.opacity = CGFloat(0.5 * (1 - min(lift * 1.3, 0.6)))
        marker.scale = SCNVector3(scale, scale, scale)
        marker.position.y = 2.45 + lift + 0.12 * markerPulse
    }
}
