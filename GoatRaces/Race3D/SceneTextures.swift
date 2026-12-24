import SceneKit
import UIKit

/// Procedural textures for the 3D race: everything with a number or lettering on it, plus the
/// sand, sky and particle sprites. Generated once per race on the main thread.
enum SceneTextures {
    static func image(width: CGFloat, height: CGFloat, opaque: Bool = false,
                      _ draw: (CGContext, CGRect) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = opaque
        format.preferredRange = .standard   // plain 8-bit RGBA: the only kind SceneKit textures need
        let size = CGSize(width: width, height: height)
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            draw(ctx.cgContext, CGRect(origin: .zero, size: size))
        }
    }

    static func font(_ size: CGFloat, weight: UIFont.Weight = .black) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let rounded = base.fontDescriptor.withDesign(.rounded) else { return base }
        return UIFont(descriptor: rounded, size: size)
    }

    static func drawCentered(_ text: String, in rect: CGRect, font: UIFont, color: UIColor,
                             outline: UIColor? = nil, kern: CGFloat = 0) {
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .kern: kern]
        if let outline {
            attributes[.strokeColor] = outline
            attributes[.strokeWidth] = -6.0
        }
        let string = NSAttributedString(string: text, attributes: attributes)
        let size = string.size()
        string.draw(at: CGPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
    }

    // MARK: Sky

    /// 2:1 equirectangular gradient: used as both the backdrop and the image-based light.
    static func sky() -> UIImage {
        image(width: 1024, height: 512, opaque: true) { ctx, rect in
            let space = CGColorSpaceCreateDeviceRGB()
            let colors = [
                UIColor(red: 0.13, green: 0.44, blue: 0.90, alpha: 1).cgColor,   // zenith
                UIColor(red: 0.36, green: 0.66, blue: 0.96, alpha: 1).cgColor,
                UIColor(red: 0.80, green: 0.93, blue: 0.99, alpha: 1).cgColor,   // horizon
                UIColor(red: 0.80, green: 0.93, blue: 0.99, alpha: 1).cgColor,
                UIColor(red: 0.90, green: 0.84, blue: 0.68, alpha: 1).cgColor,   // sand bounce
            ] as CFArray
            let stops: [CGFloat] = [0, 0.30, 0.495, 0.52, 1]
            if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: stops) {
                ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: rect.height), options: [])
            }
        }
    }

    static let horizonColor = UIColor(red: 0.80, green: 0.93, blue: 0.99, alpha: 1)

    // MARK: Ground

    /// Tileable sand: a base tone with soft blotches and specks. `raked` adds faint grooves along
    /// the running direction for the groomed course.
    static func sand(base: UIColor, raked: Bool) -> UIImage {
        var rng = SystemRandomNumberGenerator()
        return image(width: 256, height: 256, opaque: true) { ctx, rect in
            base.setFill()
            ctx.fill(rect)
            func wrapped(_ r: CGRect, _ body: (CGRect) -> Void) {
                for dx in [-rect.width, 0, rect.width] {
                    for dy in [-rect.height, 0, rect.height] {
                        body(r.offsetBy(dx: dx, dy: dy))
                    }
                }
            }
            for _ in 0..<90 {
                let w = CGFloat.random(in: 18...60, using: &rng)
                let h = w * CGFloat.random(in: 0.4...0.9, using: &rng)
                let r = CGRect(x: .random(in: 0...256, using: &rng), y: .random(in: 0...256, using: &rng), width: w, height: h)
                let light = Bool.random(using: &rng)
                (light ? UIColor.white : UIColor(red: 0.45, green: 0.30, blue: 0.12, alpha: 1))
                    .withAlphaComponent(light ? 0.07 : 0.05).setFill()
                wrapped(r) { ctx.fillEllipse(in: $0) }
            }
            for _ in 0..<500 {
                let s = CGFloat.random(in: 1...2.4, using: &rng)
                let r = CGRect(x: .random(in: 0...256, using: &rng), y: .random(in: 0...256, using: &rng), width: s, height: s)
                (Bool.random(using: &rng) ? UIColor.white.withAlphaComponent(0.22)
                                          : UIColor(red: 0.42, green: 0.28, blue: 0.14, alpha: 0.16)).setFill()
                ctx.fillEllipse(in: r)
            }
            if raked {
                for i in 0..<32 {
                    let y = CGFloat(i) * 8 + 2
                    UIColor(red: 0.40, green: 0.26, blue: 0.12, alpha: 0.10).setFill()
                    ctx.fill(CGRect(x: 0, y: y, width: 256, height: 2))
                    UIColor.white.withAlphaComponent(0.08).setFill()
                    ctx.fill(CGRect(x: 0, y: y + 2, width: 256, height: 1.5))
                }
            }
        }
    }

    // MARK: Particles

    static func softDot() -> UIImage {
        image(width: 64, height: 64) { ctx, rect in
            let space = CGColorSpaceCreateDeviceRGB()
            let colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
                let c = CGPoint(x: rect.midX, y: rect.midY)
                ctx.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c, endRadius: 32, options: [])
            }
        }
    }

    /// Soft dark blob laid on the sand under each goat.
    static func contactShadow() -> UIImage {
        image(width: 128, height: 128) { ctx, rect in
            let space = CGColorSpaceCreateDeviceRGB()
            let colors = [UIColor(white: 0, alpha: 0.9).cgColor, UIColor(white: 0, alpha: 0.55).cgColor,
                          UIColor(white: 0, alpha: 0).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.45, 1]) {
                let c = CGPoint(x: rect.midX, y: rect.midY)
                ctx.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c, endRadius: 64, options: [])
            }
        }
    }

    static func confettiPiece() -> UIImage {
        image(width: 16, height: 10) { ctx, rect in
            UIColor.white.setFill()
            ctx.fill(rect.insetBy(dx: 1, dy: 1))
        }
    }

    // MARK: Numbers

    /// The floating pin above each goat: a coloured disc with the goat's number and a pointer.
    static func numberPin(_ number: Int, color: UIColor) -> UIImage {
        image(width: 256, height: 320) { ctx, _ in
            let disc = CGRect(x: 18, y: 18, width: 220, height: 220)
            let pointer = UIBezierPath()
            pointer.move(to: CGPoint(x: 128, y: 308))
            pointer.addLine(to: CGPoint(x: 70, y: 214))
            pointer.addLine(to: CGPoint(x: 186, y: 214))
            pointer.close()
            ctx.setShadow(offset: CGSize(width: 0, height: 5), blur: 9, color: UIColor.black.withAlphaComponent(0.45).cgColor)
            UIColor.white.setFill()
            pointer.fill()
            ctx.fillEllipse(in: disc)
            ctx.setShadow(offset: .zero, blur: 0, color: nil)
            color.setFill()
            let inner = UIBezierPath()
            inner.move(to: CGPoint(x: 128, y: 286))
            inner.addLine(to: CGPoint(x: 88, y: 220))
            inner.addLine(to: CGPoint(x: 168, y: 220))
            inner.close()
            inner.fill()
            ctx.fillEllipse(in: disc.insetBy(dx: 15, dy: 15))
            drawCentered("\(number)", in: disc.offsetBy(dx: 0, dy: -2), font: font(150), color: .white)
        }
    }

    /// White number for the side of the racing blanket.
    static func blanketNumber(_ number: Int) -> UIImage {
        image(width: 256, height: 256) { _, rect in
            drawCentered("\(number)", in: rect, font: font(210), color: .white,
                         outline: UIColor.black.withAlphaComponent(0.55))
        }
    }

    /// Number painted on the sand behind the start line.
    static func lanePad(_ number: Int, color: UIColor) -> UIImage {
        image(width: 256, height: 256) { ctx, rect in
            let disc = rect.insetBy(dx: 14, dy: 14)
            UIColor.white.withAlphaComponent(0.92).setFill()
            ctx.fillEllipse(in: disc)
            color.setFill()
            ctx.fillEllipse(in: disc.insetBy(dx: 14, dy: 14))
            drawCentered("\(number)", in: rect, font: font(150), color: .white)
        }
    }

    static func furlongSign(_ number: Int) -> UIImage {
        image(width: 256, height: 256) { ctx, rect in
            let board = UIBezierPath(roundedRect: rect.insetBy(dx: 6, dy: 6), cornerRadius: 44)
            UIColor(red: 0.13, green: 0.20, blue: 0.36, alpha: 1).setFill()
            board.fill()
            let inner = UIBezierPath(roundedRect: rect.insetBy(dx: 22, dy: 22), cornerRadius: 32)
            UIColor(red: 1.0, green: 0.97, blue: 0.90, alpha: 1).setFill()
            inner.fill()
            drawCentered("\(number)", in: rect, font: font(170), color: UIColor(red: 0.13, green: 0.20, blue: 0.36, alpha: 1))
            _ = ctx
        }
    }

    // MARK: Branding

    static let logo: UIImage? = UIImage(named: "BoonStreetLogo")

    /// Heavy condensed face in the spirit of the Boon Street Market logo lettering.
    static func brandFont(_ size: CGFloat) -> UIFont {
        for name in ["Impact", "HelveticaNeue-CondensedBlack", "AvenirNextCondensed-Heavy", "DINCondensed-Bold"] {
            if let font = UIFont(name: name, size: size) { return font }
        }
        return UIFont.systemFont(ofSize: size, weight: .black)
    }

    /// The logo redrawn into a plain bitmap. The asset-catalog image itself can arrive in a
    /// pixel format Metal refuses as a texture, so it is never handed to SceneKit directly.
    static func logoTexture() -> UIImage {
        image(width: 512, height: 512, opaque: true) { _, rect in
            drawLogo(in: rect)
        }
    }

    private static func drawLogo(in rect: CGRect) {
        if let logo {
            logo.draw(in: rect)
        } else {
            UIColor.white.setFill()
            UIRectFill(rect)
        }
    }

    /// The long white sign on the market's balcony.
    static func marketBandSign(_ text: String) -> UIImage {
        image(width: 1792, height: 256, opaque: true) { ctx, rect in
            UIColor.black.setFill()
            ctx.fill(rect)
            UIColor.white.setFill()
            ctx.fill(rect.insetBy(dx: 16, dy: 16))
            drawCentered(text.uppercased(), in: rect.offsetBy(dx: 0, dy: 4), font: brandFont(190), color: .black, kern: 6)
        }
    }

    static func finishBanner() -> UIImage {
        image(width: 2048, height: 192, opaque: true) { ctx, rect in
            UIColor.white.setFill()
            ctx.fill(rect)
            let cell: CGFloat = 48
            UIColor(white: 0.08, alpha: 1).setFill()
            for col in 0..<Int(rect.width / cell) + 1 {
                for row in 0..<4 where (row + col) % 2 == 0 {
                    ctx.fill(CGRect(x: CGFloat(col) * cell, y: CGFloat(row) * cell, width: cell, height: cell))
                }
            }
            let plate = CGRect(x: rect.midX - 400, y: 16, width: 800, height: 160)
            UIColor.black.setFill()
            ctx.fill(plate)
            UIColor.white.setFill()
            ctx.fill(plate.insetBy(dx: 12, dy: 12))
            drawCentered("FINISH", in: plate.offsetBy(dx: 0, dy: 4), font: brandFont(132), color: .black, kern: 14)
            for x in [plate.minX - 250, plate.maxX + 74] {
                drawLogo(in: CGRect(x: x, y: 8, width: 176, height: 176))
            }
        }
    }

    static func checkerStrip() -> UIImage {
        image(width: 64, height: 512, opaque: true) { ctx, rect in
            UIColor.white.setFill()
            ctx.fill(rect)
            UIColor(white: 0.1, alpha: 1).setFill()
            for col in 0..<2 {
                for row in 0..<16 where (row + col) % 2 == 0 {
                    ctx.fill(CGRect(x: col * 32, y: row * 32, width: 32, height: 32))
                }
            }
        }
    }

    /// Banner hung on the seawall: logo, event name, prize.
    static func venueBanner(title: String, subtitle: String) -> UIImage {
        image(width: 2048, height: 320, opaque: true) { ctx, rect in
            UIColor.white.setFill()
            ctx.fill(rect)
            UIColor.black.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: rect.width, height: 14))
            ctx.fill(CGRect(x: 0, y: rect.height - 14, width: rect.width, height: 14))
            drawLogo(in: CGRect(x: 36, y: 30, width: 260, height: 260))
            drawLogo(in: CGRect(x: rect.width - 296, y: 30, width: 260, height: 260))
            let text = CGRect(x: 320, y: 0, width: rect.width - 640, height: rect.height)
            drawCentered(title.uppercased(), in: text.offsetBy(dx: 0, dy: -44), font: brandFont(190), color: .black, kern: 10)
            drawCentered(subtitle.uppercased(), in: text.offsetBy(dx: 0, dy: 96), font: font(54, weight: .heavy),
                         color: UIColor(red: 0.80, green: 0.30, blue: 0.08, alpha: 1), kern: 8)
        }
    }
}

extension SCNMaterial {
    /// Physically based material matching the ones exported from Blender.
    static func surface(_ contents: Any, roughness: CGFloat = 0.9) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = contents
        m.roughness.contents = roughness
        m.metalness.contents = 0.0
        return m
    }

    /// Alpha-blended decal that sits on top of another surface.
    static func decal(_ image: UIImage, lit: Bool = true) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = lit ? .physicallyBased : .constant
        m.diffuse.contents = image
        m.roughness.contents = 0.9
        m.blendMode = .alpha
        m.writesToDepthBuffer = false
        return m
    }
}
