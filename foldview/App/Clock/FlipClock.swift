import Projection
import SceneKit
import UIKit
import simd

/// L'horloge à volets : un boîtier ivoire penché en arrière, une façade sombre et quatre cartes à chiffres (six avec
/// les secondes), chacune coupée en deux par sa charnière. Quand un chiffre change, le demi-volet du haut bascule
/// vers le bas en une demi-seconde et découvre le nouveau chiffre.
///
/// Les chiffres sont des images dessinées une fois pour toutes ; une carte n'en montre jamais que la moitié haute ou
/// la moitié basse. La date et « AM »/« PM » tiennent sur deux plaquettes sous les cartes.
final class FlipClock: ClockFace {
    let node = SCNNode()
    var placement: Placement?
    var options = ClockOptions() {
        didSet { if oldValue != options { rebuild() } }
    }

    /// Une carte : les deux moitiés fixes du chiffre, et le volet qui ne sort que le temps d'une bascule.
    private final class Card {
        let holder = SCNNode()
        let flap = SCNNode()
        /// La moitié haute et la moitié basse, fixes.
        let top: SCNMaterial
        let bottom: SCNMaterial
        /// L'endroit du volet (le haut de l'ancien chiffre) et son envers (le bas du nouveau).
        let front: SCNMaterial
        let back: SCNMaterial
        var shown: Character = " "
        /// Le début de la bascule en cours (`RoomFrame.time`). `nil` : la carte est au repos.
        var start: TimeInterval?

        init(top: SCNMaterial, bottom: SCNMaterial, front: SCNMaterial, back: SCNMaterial) {
            self.top = top
            self.bottom = bottom
            self.front = front
            self.back = back
        }
    }

    /// L'inclinaison du boîtier vers l'arrière, en radians.
    private static let lean: Float = 0.26
    /// La durée d'une bascule, en secondes.
    private static let flipTime: Double = 0.5
    /// La couleur de la façade : le fond des cartes la reprend, pour que leurs coins arrondis s'y fondent.
    private static let ground: UInt32 = 0x15171A
    /// La finesse des étiquettes : points d'image par unité de l'horloge.
    private static let density: Float = 2600
    private static let labelHeight: Float = 0.034

    private var cards: [Card] = []
    /// Combien de cartes sont en train de basculer.
    private var flipping: Int = 0
    /// L'heure affichée, en secondes depuis minuit. −1 : rien encore.
    private var stamp: Int = -1
    private var dateFace: SCNMaterial?
    private var dateWidth: Float = 0
    private var dateShown: String = ""
    private var suffixFace: SCNMaterial?
    private var suffixWidth: Float = 0
    private var suffixShown: String = ""

    init() {
        rebuild()
    }

    // MARK: RoomFeature

    func layout(_ anchors: RoomAnchors) {
        settle(anchors)
    }

    func update(_ frame: RoomFrame) {
        let reading: ClockReading = ClockSource.now()
        let second: Int = options.showSeconds ? reading.second : 0
        let now: Int = (reading.hour * 60 + reading.minute) * 60 + second
        if now != stamp {
            stamp = now
            // Une heure figée (captures) s'affiche d'un coup : l'image est juste dès la première.
            let time: TimeInterval? = ClockSource.frozen == nil ? frame.time : nil
            show(reading, flipAt: time)
        }
        if flipping > 0 { animate(frame.time) }
    }

    // MARK: Construire

    /// Refait toute l'horloge d'après les options. Rare : seulement quand l'utilisateur touche à un réglage.
    private func rebuild() {
        node.childNodes.forEach { $0.removeFromParentNode() }
        cards = []
        flipping = 0
        stamp = -1
        dateFace = nil
        suffixFace = nil
        dateShown = ""
        suffixShown = ""

        // Avec les secondes, six cartes plus petites tiennent dans la même largeur.
        let count: Int = options.showSeconds ? 6 : 4
        let k: Float = options.showSeconds ? 0.7 : 1
        let cardW: Float = 0.125 * k
        let cardH: Float = 0.2 * k
        /// L'écart entre les deux cartes d'une paire, puis entre deux paires.
        let inner: Float = 0.012 * k
        let outer: Float = 0.045 * k
        let pairs: Int = count / 2
        let rowW: Float = Float(count) * cardW + Float(pairs) * inner + Float(pairs - 1) * outer
        // Sous les cartes, une bande pour les plaquettes : seulement s'il y a quelque chose à y écrire.
        let hasBand: Bool = options.showDate || !options.use24Hour
        let bandH: Float = hasBand ? 0.06 : 0
        let margin: Float = 0.03
        let width: Float = rowW + 0.07
        let height: Float = bandH + margin + cardH + margin
        let depth: Float = 0.12
        let faceZ: Float = depth / 2
        let rowY: Float = bandH + margin + cardH / 2

        // Le boîtier penche en arrière : son arête arrière touche le sol, l'avant repose sur une barre.
        let lean: Float = FlipClock.lean
        let lift: Float = depth / 2 * sin(lean)
        let body = SCNNode()
        body.simdPosition = Vec3(0, lift, 0.03)
        body.simdEulerAngles = Vec3(-lean, 0, 0)
        node.addChildNode(body)

        // Tout ce qui ne bouge pas est fondu en une seule forme à la fin.
        let shell = SCNNode()
        let ivory: SCNMaterial = Paint.gloss(UIColor(hex: 0xEFE8DA), shine: 0.35)
        let dark: SCNMaterial = Paint.matte(UIColor(hex: FlipClock.ground))
        let steel: SCNMaterial = Paint.gloss(UIColor(hex: 0xB4B8BF), shine: 0.8)
        let accent: SCNMaterial = Paint.gloss(UIColor(hex: 0xE2703A), shine: 0.5)
        shell.addChildNode(Build.box(Vec3(width, height, depth), at: Vec3(0, height / 2, 0), material: ivory, chamfer: 0.022))
        shell.addChildNode(Build.box(Vec3(rowW + 0.034, cardH + 0.026, 0.012), at: Vec3(0, rowY, faceZ), material: dark, chamfer: 0.004))
        // Sur le dessus, la touche qu'on voit d'en haut
        shell.addChildNode(Build.box(Vec3(width * 0.3, 0.014, depth * 0.42), at: Vec3(0, height + 0.003, 0), material: accent, chamfer: 0.005))
        // La barre d'appui, sous l'avant : elle touche à la fois le dessous du boîtier et le sol.
        let footR: Float = 0.012
        let footZ: Float = (footR * (1 + cos(lean)) - lift) / sin(lean)
        let foot = Build.cylinder(radius: footR, height: width * 0.86, at: Vec3(0, -footR, footZ), material: steel)
        foot.simdEulerAngles = Vec3(0, 0, Float.pi / 2)
        shell.addChildNode(foot)

        // Les cartes, par paires ; entre deux paires, les deux points.
        let cardZ: Float = faceZ + 0.010
        var x: Float = -rowW / 2
        for i in 0..<count {
            let card = FlipClock.makeCard(width: cardW, height: cardH)
            card.holder.simdPosition = Vec3(x + cardW / 2, rowY, cardZ)
            body.addChildNode(card.holder)
            cards.append(card)
            x += cardW
            if i % 2 == 0 {
                x += inner
            } else {
                // L'axe de la paire : on en voit les bouts de chaque côté, et un filet dans la fente des charnières.
                let pairW: Float = cardW * 2 + inner
                shell.addChildNode(Build.box(Vec3(pairW + 0.016, 0.004 * k, 0.006), at: Vec3(x - pairW / 2, rowY, cardZ - 0.004), material: steel))
                if i < count - 1 {
                    for side in [-1, 1] as [Float] {
                        let at = Vec3(x + outer / 2, rowY + side * cardH * 0.17, faceZ + 0.006)
                        let dot = Build.sphere(radius: 0.011 * k, at: at, material: ivory)
                        dot.simdScale = Vec3(1, 1, 0.6)
                        shell.addChildNode(dot)
                    }
                    x += outer
                }
            }
        }

        // Les plaquettes : la date au milieu, « AM »/« PM » à gauche sous les heures.
        if hasBand {
            let plateY: Float = 0.042
            if options.showDate {
                dateWidth = min(0.36, rowW * 0.62)
                dateFace = FlipClock.addPlate(width: dateWidth, at: Vec3(0, plateY, faceZ), material: dark, shell: shell, body: body)
            }
            if !options.use24Hour {
                suffixWidth = 0.085
                suffixFace = FlipClock.addPlate(width: suffixWidth, at: Vec3(-rowW / 2 + suffixWidth / 2, plateY, faceZ), material: dark,
                                                shell: shell, body: body)
            }
        }

        let solid = shell.flattenedClone()
        solid.castsShadow = true
        body.addChildNode(solid)

        // L'heure du moment, sans bascule.
        show(ClockSource.now(), flipAt: nil)
    }

    /// Une carte de cette taille, centrée sur sa charnière, face vers +z.
    private static func makeCard(width w: Float, height h: Float) -> Card {
        /// La demi-fente de la charnière, en longueur puis en part de l'image.
        let gap: Float = h * 0.012
        let cut: Float = gap / h
        /// De combien le volet se tient devant (ou derrière) les moitiés fixes.
        let e: Float = 0.003
        let x0: Float = -w / 2
        let x1: Float = w / 2
        let upper: [Vec3] = [Vec3(x0, gap, 0), Vec3(x1, gap, 0), Vec3(x1, h / 2, 0), Vec3(x0, h / 2, 0)]
        let lower: [Vec3] = [Vec3(x0, -h / 2, 0), Vec3(x1, -h / 2, 0), Vec3(x1, -gap, 0), Vec3(x0, -gap, 0)]
        let upperUV: [Vec2] = [Vec2(0, 0.5 - cut), Vec2(1, 0.5 - cut), Vec2(1, 0), Vec2(0, 0)]
        let lowerUV: [Vec2] = [Vec2(0, 1), Vec2(1, 1), Vec2(1, 0.5 + cut), Vec2(0, 0.5 + cut)]
        // L'envers du volet porte le bas du nouveau chiffre, tête en bas tant que le volet est levé : une fois le volet
        // retourné autour de la charnière, il se lit à l'endroit.
        let turnedUV: [Vec2] = [Vec2(0, 0.5 + cut), Vec2(1, 0.5 + cut), Vec2(1, 1), Vec2(0, 1)]
        let frontCorners: [Vec3] = upper.map { $0 + Vec3(0, 0, e) }
        let backCorners: [Vec3] = upper.map { $0 - Vec3(0, 0, e) }

        let blank: SCNMaterial = Paint.image(FlipClock.blank)
        let top = Build.panel(upper, uv: upperUV, material: blank)
        let bottom = Build.panel(lower, uv: lowerUV, material: blank)
        let front = Build.panel(frontCorners, uv: upperUV, material: blank)
        let back = Build.panel(backCorners, uv: turnedUV, material: blank)
        let card = Card(top: FlipClock.material(of: top), bottom: FlipClock.material(of: bottom),
                        front: FlipClock.material(of: front), back: FlipClock.material(of: back))
        // Les cartes sont à fleur de façade : leur ombre ne se verrait pas.
        for piece in [top, bottom, front, back] { piece.castsShadow = false }
        card.holder.addChildNode(top)
        card.holder.addChildNode(bottom)
        card.flap.addChildNode(front)
        card.flap.addChildNode(back)
        card.flap.isHidden = true
        card.holder.addChildNode(card.flap)
        return card
    }

    /// La matière d'un pan (`Build.panel` en fait une copie : c'est celle-là qu'il faut garder pour changer l'image).
    private static func material(of panel: SCNNode) -> SCNMaterial {
        if let found = panel.geometry?.firstMaterial { return found }
        let spare = SCNMaterial()
        panel.geometry?.firstMaterial = spare
        return spare
    }

    /// Une plaquette sombre sur la façade : son fond va dans la partie fixe, son étiquette reste à part pour qu'on
    /// puisse changer le texte. Rend la matière de l'étiquette.
    private static func addPlate(width: Float, at center: Vec3, material: SCNMaterial, shell: SCNNode, body: SCNNode) -> SCNMaterial {
        shell.addChildNode(Build.box(Vec3(width, labelHeight + 0.008, 0.008), at: center, material: material, chamfer: 0.002))
        let w: Float = (width - 0.01) / 2
        let h: Float = labelHeight / 2
        let z: Float = center.z + 0.0052
        let corners: [Vec3] = [Vec3(center.x - w, center.y - h, z), Vec3(center.x + w, center.y - h, z),
                               Vec3(center.x + w, center.y + h, z), Vec3(center.x - w, center.y + h, z)]
        let label = Build.panel(corners, material: Paint.image(FlipClock.drawLabel("", plateWidth: width)))
        label.castsShadow = false
        body.addChildNode(label)
        return FlipClock.material(of: label)
    }

    // MARK: Afficher

    /// Met les cartes et les plaquettes à l'heure. `time` : l'instant où commencent les bascules ; `nil` : sans bascule.
    private func show(_ reading: ClockReading, flipAt time: TimeInterval?) {
        var text: String = reading.hourText(options)
        // Sur 12 heures, « 9 » laisse la première carte vide.
        if text.count < 2 { text = " " + text }
        text += reading.minuteText
        if options.showSeconds { text += reading.secondText }
        var index: Int = 0
        for symbol in text {
            if index < cards.count { set(cards[index], to: symbol, flipAt: time) }
            index += 1
        }

        if let dateFace {
            let date: String = reading.dateText
            if date != dateShown {
                dateShown = date
                dateFace.diffuse.contents = FlipClock.drawLabel(date, plateWidth: dateWidth)
            }
        }
        if let suffixFace, let suffix = reading.suffix(options), suffix != suffixShown {
            suffixShown = suffix
            suffixFace.diffuse.contents = FlipClock.drawLabel(suffix, plateWidth: suffixWidth)
        }
    }

    private func set(_ card: Card, to symbol: Character, flipAt time: TimeInterval?) {
        guard symbol != card.shown else { return }
        let old: UIImage = FlipClock.image(card.shown)
        let new: UIImage = FlipClock.image(symbol)
        // Une bascule encore en cours est tenue pour finie : le bas montre déjà l'ancien chiffre (voir plus bas).
        if card.start != nil {
            card.start = nil
            flipping -= 1
        }
        card.shown = symbol
        // Le haut du nouveau chiffre attend derrière le volet.
        card.top.diffuse.contents = new
        guard let time else {
            card.bottom.diffuse.contents = new
            card.flap.isHidden = true
            return
        }
        card.bottom.diffuse.contents = old
        card.front.diffuse.contents = old
        card.back.diffuse.contents = new
        card.flap.simdEulerAngles = Vec3(0, 0, 0)
        card.flap.isHidden = false
        card.start = time
        flipping += 1
    }

    /// Fait tomber les volets en cours de bascule.
    private func animate(_ time: TimeInterval) {
        for card in cards {
            guard let start = card.start else { continue }
            let t: Float = Float((time - start) / FlipClock.flipTime)
            if t >= 1 {
                // Le volet est arrivé : la moitié basse prend le nouveau chiffre, le volet se range.
                card.bottom.diffuse.contents = FlipClock.image(card.shown)
                card.flap.isHidden = true
                card.start = nil
                flipping -= 1
            } else {
                // Il part doucement et arrive vite, comme une lame qui tombe.
                let p: Float = max(0, t)
                let eased: Float = p * p * (1.6 - 0.6 * p)
                card.flap.simdEulerAngles = Vec3(eased * Float.pi, 0, 0)
            }
        }
    }

    // MARK: Les images

    /// Les cartes, dessinées une fois : les dix chiffres et la carte vide.
    private static let cardImages: [Character: UIImage] = {
        var images: [Character: UIImage] = [:]
        for symbol in "0123456789" { images[symbol] = FlipClock.drawCard(symbol) }
        return images
    }()

    private static let blank: UIImage = FlipClock.drawCard(" ")

    private static func image(_ symbol: Character) -> UIImage {
        cardImages[symbol] ?? blank
    }

    private static func drawCard(_ symbol: Character) -> UIImage {
        Paint.draw(width: 240, height: 384) { c, size in
            c.setFillColor(UIColor(hex: FlipClock.ground).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            // La carte : coins arrondis, le haut un peu plus clair que le bas.
            c.saveGState()
            c.addPath(UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 22).cgPath)
            c.clip()
            c.setFillColor(UIColor(hex: 0x2E3137).cgColor)
            c.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height / 2))
            c.setFillColor(UIColor(hex: 0x24272C).cgColor)
            c.fill(CGRect(x: 0, y: size.height / 2, width: size.width, height: size.height / 2))
            c.restoreGState()
            guard symbol != " " else { return }

            // Le chiffre : ses capitales font six dixièmes de la carte, centrées sur la charnière.
            let text: NSString = String(symbol) as NSString
            let probe: UIFont = UIFont.systemFont(ofSize: 100, weight: .bold)
            let wanted: CGFloat = size.height * 0.6
            var font: UIFont = UIFont.systemFont(ofSize: 100 * wanted / max(1, probe.capHeight), weight: .bold)
            let ink: UIColor = UIColor(hex: 0xF4F0E6)
            var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
            let room: CGFloat = size.width * 0.86
            let natural: CGFloat = text.size(withAttributes: attributes).width
            if natural > room {
                font = UIFont.systemFont(ofSize: font.pointSize * room / natural, weight: .bold)
                attributes[.font] = font
            }
            let w: CGFloat = text.size(withAttributes: attributes).width
            let baseline: CGFloat = size.height / 2 + font.capHeight / 2
            text.draw(at: CGPoint(x: (size.width - w) / 2, y: baseline - font.ascender), withAttributes: attributes)
        }
    }

    /// Une étiquette : un texte clair sur le fond sombre des plaquettes. `plateWidth` : la largeur de la plaquette.
    private static func drawLabel(_ string: String, plateWidth: Float) -> UIImage {
        let wide: Int = max(8, Int(((plateWidth - 0.01) * density).rounded()))
        let high: Int = max(8, Int((labelHeight * density).rounded()))
        return Paint.draw(width: wide, height: high) { c, size in
            c.setFillColor(UIColor(hex: FlipClock.ground).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            guard !string.isEmpty else { return }
            let text: NSString = string as NSString
            let ink: UIColor = UIColor(hex: 0xE9E3D6)
            var font: UIFont = UIFont.systemFont(ofSize: size.height * 0.66, weight: .semibold)
            var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
            // Un texte trop long rétrécit pour tenir.
            let room: CGFloat = size.width * 0.92
            let natural: CGFloat = text.size(withAttributes: attributes).width
            if natural > room {
                font = UIFont.systemFont(ofSize: font.pointSize * room / natural, weight: .semibold)
                attributes[.font] = font
            }
            let w: CGFloat = text.size(withAttributes: attributes).width
            let baseline: CGFloat = size.height / 2 + font.capHeight / 2
            text.draw(at: CGPoint(x: (size.width - w) / 2, y: baseline - font.ascender), withAttributes: attributes)
        }
    }
}
