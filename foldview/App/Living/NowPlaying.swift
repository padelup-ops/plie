import Projection
import SceneKit
import UIKit
import simd

/// L'affiche du morceau en cours : la pochette (ou un motif dessiné s'il n'y en a pas), le titre et l'artiste dessous,
/// le tout sur une feuille tenue au mur par quatre punaises.
///
/// Objet de mur (voir `RoomAnchors.transform`) : le dos à l'origine, y vers le haut, z qui sort du mur ; centrée sur
/// l'origine, 0,24 × 0,32 (l'unité vaut le petit côté de la pièce). Le dessin n'est refait que si le morceau change.
final class NowPlayingPoster: Placeable {
    let node = SCNNode()
    let slot: Slot = .poster
    var placement: Placement?

    /// Le morceau en cours. `nil` : rien ne joue.
    var track: (title: String, artist: String, artwork: UIImage?)? { didSet { dirty = true } }

    static let width: Float = 0.24
    static let height: Float = 0.32

    private let paper: SCNMaterial
    private var dirty = true
    private var drawn = false
    private var shownTitle: String?
    private var shownArtist: String?
    private var shownArtwork: UIImage?

    init() {
        let w: Float = NowPlayingPoster.width / 2
        let h: Float = NowPlayingPoster.height / 2
        let sheet = SCNMaterial()
        sheet.lightingModel = .lambert
        sheet.diffuse.contents = UIColor(hex: 0xF4EEE2)
        sheet.diffuse.mipFilter = .linear
        sheet.diffuse.maxAnisotropy = 8
        let page: SCNNode = Build.panel([Vec3(-w, -h, 0.003), Vec3(w, -h, 0.003), Vec3(w, h, 0.003), Vec3(-w, h, 0.003)], material: sheet)
        paper = page.geometry?.firstMaterial ?? sheet
        node.addChildNode(page)

        // Les quatre punaises : des têtes rondes un peu aplaties, fondues en un seul objet.
        let pins = SCNNode()
        let head = Paint.gloss(UIColor(hex: 0xD2452F), shine: 0.7)
        for x in [-1, 1] as [Float] {
            for y in [-1, 1] as [Float] {
                let pin = SCNSphere(radius: 0.008)
                pin.segmentCount = 12
                pin.materials = [head]
                let pinNode = SCNNode(geometry: pin)
                pinNode.simdPosition = Vec3(x * (w - 0.014), y * (h - 0.014), 0.006)
                pinNode.simdScale = Vec3(1, 1, 0.6)
                pins.addChildNode(pinNode)
            }
        }
        node.addChildNode(pins.flattenedClone())
    }

    func layout(_ anchors: RoomAnchors) {
        settle(anchors)
    }

    func update(_ frame: RoomFrame) {
        guard dirty else { return }
        dirty = false
        let title: String? = track?.title
        let artist: String? = track?.artist
        let artwork: UIImage? = track?.artwork
        if drawn, title == shownTitle, artist == shownArtist, artwork === shownArtwork { return }
        drawn = true
        shownTitle = title
        shownArtist = artist
        shownArtwork = artwork
        paper.diffuse.contents = NowPlayingPoster.draw(title: title ?? T("Rien ne joue", "Nothing playing"), artist: artist ?? "",
                                                       artwork: artwork, quiet: track == nil)
    }

    // MARK: Le dessin

    private static func draw(title: String, artist: String, artwork: UIImage?, quiet: Bool) -> UIImage {
        Paint.draw(width: 384, height: 512) { c, size in
            c.setFillColor(UIColor(hex: 0xF4EEE2).cgColor)
            c.fill(CGRect(origin: .zero, size: size))

            // La pochette : un carré, rempli sans déformer l'image.
            let art = CGRect(x: 28, y: 28, width: 328, height: 328)
            var painted = false
            if let artwork, artwork.size.width > 0, artwork.size.height > 0 {
                let fill: CGFloat = max(art.width / artwork.size.width, art.height / artwork.size.height)
                let w: CGFloat = artwork.size.width * fill
                let h: CGFloat = artwork.size.height * fill
                c.saveGState()
                c.clip(to: art)
                artwork.draw(in: CGRect(x: art.midX - w / 2, y: art.midY - h / 2, width: w, height: h))
                c.restoreGState()
                painted = true
            }
            if !painted {
                // Pas de pochette : un motif à nous, dont les couleurs viennent du titre.
                var seed: UInt64 = 7
                if !quiet {
                    for scalar in (title + artist).unicodeScalars { seed = seed &* 31 &+ UInt64(scalar.value) }
                }
                pattern(c, in: art, seed: seed, quiet: quiet)
            }
            c.setStrokeColor(UIColor(white: 0, alpha: 0.2).cgColor)
            c.setLineWidth(2)
            c.stroke(art)

            // Le titre et l'artiste, chacun sur une ligne, coupés s'ils sont trop longs.
            let style = NSMutableParagraphStyle()
            style.lineBreakMode = .byTruncatingTail
            let bold: UIFont = UIFont(name: "AvenirNext-Bold", size: 38) ?? UIFont.systemFont(ofSize: 38, weight: .bold)
            let plain: UIFont = UIFont(name: "AvenirNext-Medium", size: 28) ?? UIFont.systemFont(ofSize: 28, weight: .medium)
            let first = NSAttributedString(string: title, attributes: [.font: bold, .foregroundColor: UIColor(hex: 0x1F232B), .paragraphStyle: style])
            first.draw(with: CGRect(x: 28, y: 368, width: 328, height: 54), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
            if !artist.isEmpty {
                let second = NSAttributedString(string: artist, attributes: [.font: plain, .foregroundColor: UIColor(hex: 0x6A6F78), .paragraphStyle: style])
                second.draw(with: CGRect(x: 28, y: 424, width: 328, height: 42), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
            }
            // Un filet de couleur en pied d'affiche
            c.setFillColor(UIColor(hex: 0xD2452F).cgColor)
            c.fill(CGRect(x: 28, y: 480, width: 64, height: 6))
        }
    }

    /// Le motif de l'affiche sans pochette : un disque qui se lève sur des bandes ondulées, comme des sillons.
    private static func pattern(_ c: CGContext, in rect: CGRect, seed: UInt64, quiet: Bool) {
        var dice = LivingKit.Dice(seed: seed &+ 1)
        let hue: CGFloat = dice.next()
        let strength: CGFloat = quiet ? 0.25 : 0.55
        c.saveGState()
        c.clip(to: rect)
        c.setFillColor(UIColor(hue: hue, saturation: strength, brightness: 0.3, alpha: 1).cgColor)
        c.fill(rect)

        let facing: CGFloat = (hue + 0.52).truncatingRemainder(dividingBy: 1)
        let warm = UIColor(hue: facing, saturation: strength + 0.1, brightness: 0.96, alpha: 1)
        let middle = CGPoint(x: rect.minX + rect.width * (0.36 + dice.next() * 0.28), y: rect.minY + rect.height * 0.44)
        let radius: CGFloat = rect.width * 0.26
        c.setFillColor(warm.cgColor)
        c.fillEllipse(in: CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2))
        c.setStrokeColor(warm.withAlphaComponent(0.35).cgColor)
        c.setLineWidth(3)
        for ring in 1...3 {
            let r: CGFloat = radius + CGFloat(ring) * 22
            c.strokeEllipse(in: CGRect(x: middle.x - r, y: middle.y - r, width: r * 2, height: r * 2))
        }

        for band in 0..<5 {
            let rank = CGFloat(band)
            let top: CGFloat = rect.minY + rect.height * (0.56 + 0.09 * rank)
            let bandHue: CGFloat = (hue + 0.07 * rank).truncatingRemainder(dividingBy: 1)
            c.setFillColor(UIColor(hue: bandHue, saturation: strength, brightness: 0.4 + 0.09 * rank, alpha: 0.94).cgColor)
            let phase: Double = Double(dice.next()) * 6.28
            c.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            c.addLine(to: CGPoint(x: rect.minX, y: top))
            var x: CGFloat = rect.minX
            while x <= rect.maxX {
                let along: Double = Double((x - rect.minX) / rect.width)
                let y: CGFloat = top + CGFloat(sin(along * 9.4 + phase)) * 9
                c.addLine(to: CGPoint(x: x, y: y))
                x += 8
            }
            c.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            c.closePath()
            c.fillPath()
        }
        c.restoreGState()
    }
}

/// La petite enceinte posée au sol : un caisson arrondi, deux membranes, une diode. Quand la musique joue, les
/// membranes battent et le caisson tressaute à peine.
///
/// Objet de sol (voir `RoomAnchors.transform`) : les pieds à l'origine, y vers le haut, face vers +z ; environ 0,15 de
/// large, 0,24 de haut et 0,13 de profondeur. Elle penche en arrière sur deux petits pieds, pour faire face au
/// spectateur qui la regarde d'en haut ; son dessus porte une molette.
///
/// L'app n'entend pas la musique du système : le battement est une animation (une pulsation à deux temps par seconde
/// et un tremblement plus rapide), pas une mesure du son.
final class Speaker: Placeable {
    let node = SCNNode()
    let slot: Slot = .speaker
    var placement: Placement?

    /// La musique joue-t-elle ?
    var playing: Bool = false

    private static let lean: Float = 0.2
    private static let lift: Float = 0.008
    private static let wooferHome = Vec3(0, 0.086, 0.066)
    private static let tweeterHome = Vec3(0, 0.176, 0.066)

    private let body = SCNNode()
    private let woofer = SCNNode()
    private let tweeter = SCNNode()
    private let diode: SCNMaterial
    /// De 0 (au repos) à 1 (en plein morceau) : le battement arrive et repart en douceur.
    private var level: Float = 0
    private var lit: Bool?
    private var still = true

    init() {
        let shell = Paint.gloss(UIColor(hex: 0x2C3038), shine: 0.3)
        let face = Paint.matte(UIColor(hex: 0x1A1C21))
        let rubber = Paint.matte(UIColor(hex: 0x33363D))
        let cone = Paint.matte(UIColor(hex: 0x595E66))
        let cap = Paint.gloss(UIColor(hex: 0xA9AFB8), shine: 0.8)
        let accent = Paint.gloss(UIColor(hex: 0xE8793A), shine: 0.5)
        let light = Paint.glow(UIColor(hex: 0x1E3A28))
        diode = light

        // Le caisson, sa façade, la molette du dessus
        body.addChildNode(Build.box(Vec3(0.15, 0.23, 0.12), at: Vec3(0, 0.115, 0), material: shell, chamfer: 0.022))
        body.addChildNode(Build.box(Vec3(0.126, 0.206, 0.008), at: Vec3(0, 0.115, 0.058), material: face, chamfer: 0.004))
        body.addChildNode(Build.cylinder(radius: 0.03, height: 0.008, at: Vec3(0, 0.233, 0), material: accent))
        body.addChildNode(Build.cylinder(radius: 0.022, height: 0.004, at: Vec3(0, 0.238, 0), material: shell))
        body.addChildNode(Build.sphere(radius: 0.0045, at: Vec3(0, 0.240, 0.014), material: cap))

        // La grande membrane : un jonc de caoutchouc qui ne bouge pas, un cône et son cache qui battent.
        body.addChildNode(Speaker.ring(radius: 0.046, pipe: 0.006, at: Speaker.wooferHome, material: rubber))
        let bowl: SCNNode = Build.sphere(radius: 0.042, at: Vec3(0, 0, 0), material: cone)
        bowl.simdScale = Vec3(1, 1, 0.2)
        woofer.addChildNode(bowl)
        let dome: SCNNode = Build.sphere(radius: 0.015, at: Vec3(0, 0, 0.006), material: cap)
        dome.simdScale = Vec3(1, 1, 0.6)
        woofer.addChildNode(dome)
        woofer.simdPosition = Speaker.wooferHome
        body.addChildNode(woofer)

        // La petite
        body.addChildNode(Speaker.ring(radius: 0.021, pipe: 0.004, at: Speaker.tweeterHome, material: rubber))
        let small: SCNNode = Build.sphere(radius: 0.017, at: Vec3(0, 0, 0), material: cap)
        small.simdScale = Vec3(1, 1, 0.45)
        tweeter.addChildNode(small)
        tweeter.simdPosition = Speaker.tweeterHome
        body.addChildNode(tweeter)

        // La diode, dans un coin de la façade
        body.addChildNode(Build.sphere(radius: 0.005, at: Vec3(0.048, 0.205, 0.063), material: light))

        // Le caisson penche en arrière : l'arrière repose au sol, l'avant sur deux petits pieds.
        body.simdPosition = Vec3(0, Speaker.lift, 0)
        body.simdEulerAngles = Vec3(-Speaker.lean, 0, 0)
        node.addChildNode(body)
        for side in [-1, 1] as [Float] {
            node.addChildNode(Build.cylinder(radius: 0.011, height: 0.026, at: Vec3(side * 0.048, 0.013, 0.046), material: rubber))
        }
    }

    /// Un jonc (un tore) tourné face au spectateur.
    private static func ring(radius: Float, pipe: Float, at center: Vec3, material: SCNMaterial) -> SCNNode {
        let torus = SCNTorus(ringRadius: CGFloat(radius), pipeRadius: CGFloat(pipe))
        torus.materials = [material]
        let ringNode = SCNNode(geometry: torus)
        ringNode.simdPosition = center
        ringNode.simdEulerAngles = Vec3(.pi / 2, 0, 0)
        return ringNode
    }

    func layout(_ anchors: RoomAnchors) {
        settle(anchors)
    }

    func update(_ frame: RoomFrame) {
        if lit != playing {
            lit = playing
            let color: UIColor = playing ? UIColor(hex: 0x5CF28C) : UIColor(hex: 0x1E3A28)
            diode.diffuse.contents = color
            diode.emission.contents = color
        }
        let goal: Float = playing ? 1 : 0
        if level != goal {
            level += (goal - level) * (1 - exp(-frame.dt * 5))
            if abs(level - goal) < 0.004 { level = goal }
        }
        if level == 0 {
            // Au repos : tout revient à sa place, une fois.
            if !still {
                still = true
                pose(kick: 0, buzz: 0, hiss: 0)
            }
            return
        }
        still = false
        // La pulsation : deux coups par seconde, une attaque franche puis la membrane revient ; un coup sur quatre
        // est plus appuyé. Par-dessus, un tremblement rapide.
        let beats: Double = frame.time * 2
        let within: Double = beats - beats.rounded(.down)
        let strong: Bool = Int(beats.rounded(.down)) % 4 == 0
        let kick: Float = Float(exp(-within * 6)) * (strong ? 1 : 0.7)
        let buzz: Float = Float(sin(frame.time * 2 * .pi * 27))
        let hiss: Float = Float(sin(frame.time * 2 * .pi * 41 + 1.3))
        pose(kick: kick * level, buzz: buzz * level, hiss: hiss * level)
    }

    private func pose(kick: Float, buzz: Float, hiss: Float) {
        woofer.simdPosition = Speaker.wooferHome + Vec3(0, 0, kick * 0.008 + buzz * 0.0012)
        let swell: Float = 1 + kick * 0.05
        woofer.simdScale = Vec3(swell, swell, 1)
        tweeter.simdPosition = Speaker.tweeterHome + Vec3(0, 0, hiss * 0.0012 * (0.4 + 0.6 * kick))
        body.simdPosition = Vec3(0, Speaker.lift + kick * 0.003, 0)
        body.simdEulerAngles = Vec3(-Speaker.lean, 0, buzz * 0.004)
    }
}
