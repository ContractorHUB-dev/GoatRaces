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
            drawCentered("\(number)", in: disc.offsetBy(dx: 0, dy: -2), font: font(number > 9 ? 112 : 150), color: .white)
        }
    }

    /// White number for the side of the racing blanket.
    static func blanketNumber(_ number: Int) -> UIImage {
        image(width: 256, height: 256) { _, rect in
            drawCentered("\(number)", in: rect, font: font(number > 9 ? 150 : 210), color: .white,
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

    static var logo: UIImage? { VenueLogo.current }

    static func brandFont(_ size: CGFloat) -> UIFont { Theme.brandUIFont(size) }

    /// The logo redrawn into a plain bitmap. The asset-catalog image itself can arrive in a
    /// pixel format Metal refuses as a texture, so it is never handed to SceneKit directly.
    static func logoTexture() -> UIImage {
        image(width: 512, height: 512, opaque: true) { _, rect in
            drawLogo(in: rect)
        }
    }

    private static func drawLogo(in rect: CGRect) {
        if let logo {
            // An uploaded logo can have see-through corners: give it a white board to sit on.
            UIColor.white.setFill()
            UIRectFill(rect)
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

    // MARK: Costume

    /// The sign taped to the rookie.
    static func kickMeSign() -> UIImage {
        image(width: 340, height: 220) { ctx, rect in
            UIColor(red: 1.0, green: 0.99, blue: 0.93, alpha: 1).setFill()
            ctx.fill(rect.insetBy(dx: 6, dy: 14))
            UIColor(red: 0.85, green: 0.82, blue: 0.6, alpha: 0.9).setFill()
            ctx.fill(CGRect(x: rect.midX - 50, y: 0, width: 100, height: 34))   // tape
            let marker = ["MarkerFelt-Wide", "Noteworthy-Bold", "ChalkboardSE-Bold"].lazy.compactMap { UIFont(name: $0, size: 92) }.first
                ?? font(92)
            drawCentered("KICK", in: rect.offsetBy(dx: 0, dy: -30), font: marker, color: .black)
            drawCentered("ME", in: rect.offsetBy(dx: 0, dy: 54), font: marker, color: UIColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1))
        }
    }

    /// The brainiac's dashboard: one bar much taller than the rest.
    static func laptopScreen() -> UIImage {
        image(width: 136, height: 92, opaque: true) { ctx, rect in
            UIColor(red: 0.07, green: 0.12, blue: 0.22, alpha: 1).setFill()
            ctx.fill(rect)
            let heights: [CGFloat] = [18, 26, 14, 64, 22, 30]
            for (index, height) in heights.enumerated() {
                (index == 3 ? UIColor(red: 0.35, green: 0.95, blue: 0.6, alpha: 1) : UIColor(red: 0.4, green: 0.7, blue: 1.0, alpha: 1)).setFill()
                ctx.fill(CGRect(x: 14 + CGFloat(index) * 19, y: rect.height - 12 - height, width: 13, height: height))
            }
        }
    }

    // MARK: Local haunts

    /// Lettering for one of the neighbourhood spots along the course. 1536 x 448, to match the
    /// sign boards in Narragansett.usdz.
    struct PlaceSign {
        let anchor: String        // the kind of building (`Scenery.Kind.id`); "<anchor>Sign" empty in its model
        let width: CGFloat        // board width in scene units; must match the Blender script
        var title: String
        var subtitle: String
        let fontNames: [String]   // first one installed wins; falls back to the brand face
        let board: UIColor
        let ink: UIColor
        let accent: UIColor
        var glow: CGFloat = 0.2
    }

    /// How each kind of building letters its sign: the face, the board and the two inks. The
    /// words are put on by `placeSign(for:lettering:)`.
    static let placeSigns: [PlaceSign] = [
        PlaceSign(anchor: "ClamShack", width: 7.4, title: "", subtitle: "",
                  fontNames: ["Futura-CondensedExtraBold", "Futura-Bold"],
                  board: .white, ink: UIColor(red: 0.84, green: 0.13, blue: 0.13, alpha: 1),
                  accent: UIColor(red: 0.10, green: 0.25, blue: 0.55, alpha: 1)),
        PlaceSign(anchor: "Tavern", width: 7.4, title: "", subtitle: "",
                  fontNames: ["Copperplate-Bold", "Georgia-Bold"],
                  board: UIColor(red: 0.10, green: 0.26, blue: 0.19, alpha: 1),
                  ink: UIColor(red: 0.95, green: 0.76, blue: 0.30, alpha: 1),
                  accent: UIColor(red: 0.97, green: 0.94, blue: 0.84, alpha: 1)),
        PlaceSign(anchor: "Bowling", width: 8.6, title: "", subtitle: "",
                  fontNames: ["AmericanTypewriter-CondensedBold", "AmericanTypewriter-Bold"],
                  board: UIColor(red: 0.98, green: 0.94, blue: 0.83, alpha: 1),
                  ink: UIColor(red: 0.80, green: 0.14, blue: 0.12, alpha: 1),
                  accent: UIColor(red: 0.12, green: 0.19, blue: 0.45, alpha: 1)),
        PlaceSign(anchor: "Dive", width: 6.6, title: "", subtitle: "",
                  fontNames: ["SnellRoundhand-Black", "SnellRoundhand-Bold", "Noteworthy-Bold"],
                  board: UIColor(white: 0.06, alpha: 1),
                  ink: UIColor(red: 1.0, green: 0.31, blue: 0.64, alpha: 1),
                  accent: UIColor(red: 0.35, green: 0.92, blue: 1.0, alpha: 1), glow: 0.9),
        PlaceSign(anchor: "BeachBar", width: 8.2, title: "", subtitle: "",
                  fontNames: ["Noteworthy-Bold", "ChalkboardSE-Bold"],
                  board: UIColor(red: 0.13, green: 0.40, blue: 0.56, alpha: 1), ink: .white,
                  accent: UIColor(red: 1.0, green: 0.86, blue: 0.45, alpha: 1)),
        PlaceSign(anchor: "Brewery", width: 7.4, title: "", subtitle: "",
                  fontNames: ["Rockwell-Bold", "AmericanTypewriter-Bold"],
                  board: UIColor(white: 0.10, alpha: 1),
                  ink: UIColor(red: 0.96, green: 0.72, blue: 0.26, alpha: 1),
                  accent: UIColor(red: 0.95, green: 0.92, blue: 0.84, alpha: 1)),
        PlaceSign(anchor: "Pizzeria", width: 7.0, title: "", subtitle: "",
                  fontNames: ["Futura-CondensedExtraBold", "Futura-Bold"],
                  board: UIColor(red: 0.99, green: 0.97, blue: 0.90, alpha: 1),
                  ink: UIColor(red: 0.80, green: 0.13, blue: 0.12, alpha: 1),
                  accent: UIColor(red: 0.13, green: 0.47, blue: 0.27, alpha: 1)),
        PlaceSign(anchor: "IceCream", width: 5.6, title: "", subtitle: "",
                  fontNames: ["ChalkboardSE-Bold", "Noteworthy-Bold"],
                  board: UIColor(red: 1.0, green: 0.96, blue: 0.97, alpha: 1),
                  ink: UIColor(red: 0.91, green: 0.33, blue: 0.56, alpha: 1),
                  accent: UIColor(red: 0.20, green: 0.62, blue: 0.56, alpha: 1)),
    ]

    static let placeSignAspect: CGFloat = 448.0 / 1536.0

    /// A kind of building's sign, saying what `lettering` says (see `Scenery.lettering`).
    static func placeSign(for kind: Scenery.Kind, lettering: Venue.Sign) -> PlaceSign {
        var sign = placeSigns.first { $0.anchor == kind.id } ?? PlaceSign(
            anchor: kind.id, width: CGFloat(kind.signWidth), title: "", subtitle: "", fontNames: [],
            board: .white, ink: .black, accent: UIColor(white: 0.3, alpha: 1))
        sign.title = lettering.title
        sign.subtitle = lettering.subtitle
        return sign
    }

    static func placeSign(_ sign: PlaceSign) -> UIImage {
        image(width: 1536, height: 448, opaque: true) { ctx, rect in
            sign.board.setFill()
            ctx.fill(rect)
            sign.accent.setStroke()
            ctx.setLineWidth(10)
            ctx.stroke(rect.insetBy(dx: 22, dy: 22))

            func fitted(_ size: CGFloat, to text: String, width: CGFloat, names: [String], kern: CGFloat) -> UIFont {
                let base = names.lazy.compactMap { UIFont(name: $0, size: size) }.first ?? brandFont(size)
                let natural = NSAttributedString(string: text, attributes: [.font: base, .kern: kern]).size().width
                return natural > width ? base.withSize(size * width / natural) : base
            }
            let inner = rect.insetBy(dx: 70, dy: 0)
            let titleFont = fitted(250, to: sign.title, width: inner.width, names: sign.fontNames, kern: 4)
            drawCentered(sign.title, in: inner.offsetBy(dx: 0, dy: -52), font: titleFont, color: sign.ink, kern: 4)
            let subtitleFont = fitted(70, to: sign.subtitle, width: inner.width, names: [], kern: 8)
            drawCentered(sign.subtitle, in: inner.offsetBy(dx: 0, dy: 128), font: subtitleFont, color: sign.accent, kern: 8)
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
