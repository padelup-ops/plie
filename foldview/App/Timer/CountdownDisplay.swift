import Foundation
import Projection
import SceneKit
import UIKit
import simd

/// Le compte à rebours du minuteur, posé au premier plan du sol : un petit pupitre penché vers l'arrière, des chiffres
/// lumineux (`MM:SS`, ou `H:MM:SS` au-delà d'une heure) et, dessous, une barre en relief qui se vide.
///
/// Il calcule lui-même ce qu'il affiche, à chaque image, d'après `endsAt` (en marche) ou `frozenRemaining` (en pause) :
/// l'interface n'a rien à lui envoyer chaque seconde. Les chiffres ne changent de matière que quand la seconde change.
///
/// Dans son repère (voir `RoomAnchors.transform`) : pieds à l'origine, y vers le haut, face vers +z ; il tient dans une
/// boîte d'environ 0,5 de large, 0,22 de haut et 0,18 de profondeur.
final class CountdownDisplay: Placeable {
    let node = SCNNode()
    var placement: Placement?
    var slot: Slot { .countdown }

    // Ce que le minuteur lui dit (sur le fil du rendu, par `stage.change`, une fois l'objet dans la pièce)
    /// En marche : l'instant de la fin.
    var endsAt: Date?
    /// En pause ou terminé : le temps restant, figé.
    var frozenRemaining: TimeInterval?
    /// La durée complète, pour la barre.
    var total: TimeInterval = 300
    /// Ça sonne : il clignote.
    var ringing = false

    // MARK: Les mesures (repère « unité »)

    /// L'écran penche de 17° vers l'arrière : le spectateur le regarde d'en haut.
    private static let lean: Float = -0.3
    /// Le milieu de la rangée de chiffres, sur la face.
    private static let digitsY: Float = 0.118
    /// La hauteur des chiffres, et la largeur que la rangée ne dépasse pas.
    private static let digitHeight: Float = 0.1
    private static let rowWidth: Float = 0.42
    /// La largeur d'un chiffre et celle des deux-points, en hauteurs de chiffre.
    private static let digitCell: Float = 0.7
    private static let colonCell: Float = 0.3
    private static let barWidth: Float = 0.41
    private static let barHeight: Float = 0.018
    private static let barDepth: Float = 0.012
    private static let barY: Float = 0.044
    private static let barZ: Float = 0.011
    /// Le numéro des deux-points parmi les matières de chiffres.
    private static let colon = 10

    private static let screenColor = UIColor(hex: 0x0C1117)
    private static let amber = UIColor(hex: 0xFFC46B)

    // Les images des chiffres sont dessinées une fois pour toutes : dix chiffres et les deux-points.
    private static let faces: [SCNMaterial] = (0...10).map { Paint.image(CountdownDisplay.drawGlyph($0), lit: false) }
    private static let screenMaterial: SCNMaterial = CountdownDisplay.flat(CountdownDisplay.screenColor)

    // MARK: Les pièces qui bougent

    /// Tout ce qui luit (chiffres et barre) : c'est lui qu'on éteint pour clignoter.
    private let glow = SCNNode()
    private let digits = SCNNode()
    private var tiles: [SCNNode] = []
    private var planes: [SCNPlane] = []
    private let fill: SCNNode

    // Ce qui est affiché en ce moment : on ne touche à la scène que quand ça change.
    private var glyphs = [Int](repeating: 0, count: 8)
    private var shown = [Int](repeating: -1, count: 8)
    private var count = 0
    private var shownSeconds = -1
    private var shownFraction: Float = -1
    private var shownBeat: Float = 1
    private var shownLevel: Float = 1

    // MARK: Construire

    init() {
        // La barre : un volume lumineux qui rétrécit vers la gauche.
        fill = Build.box(Vec3(CountdownDisplay.barWidth, CountdownDisplay.barHeight, CountdownDisplay.barDepth),
                         at: Vec3(0, CountdownDisplay.barY, CountdownDisplay.barZ), material: Paint.glow(CountdownDisplay.amber))
        fill.castsShadow = false

        let body = Paint.gloss(UIColor(hex: 0x2B2F36), shine: 0.35)
        let brass = Paint.gloss(UIColor(hex: 0xC9A24B), shine: 0.8)

        // Le socle, à plat sur le sol
        node.addChildNode(Build.box(Vec3(0.5, 0.03, 0.18), at: Vec3(0, 0.015, 0), material: body, chamfer: 0.008))

        // La face, penchée : dans son repère, le bas est à y = 0 et le devant à z = 0.
        let face = SCNNode()
        face.simdPosition = Vec3(0, 0.022, 0.035)
        face.simdEulerAngles = Vec3(CountdownDisplay.lean, 0, 0)
        node.addChildNode(face)
        face.addChildNode(Build.box(Vec3(0.5, 0.19, 0.05), at: Vec3(0, 0.095, -0.025), material: body, chamfer: 0.012))
        // L'écran sombre, à peine en relief
        face.addChildNode(Build.box(Vec3(0.45, 0.15, 0.006), at: Vec3(0, 0.098, 0), material: CountdownDisplay.screenMaterial))
        // La rainure de la barre
        let groove = CountdownDisplay.flat(UIColor(hex: 0x1C242E))
        face.addChildNode(Build.box(Vec3(CountdownDisplay.barWidth, CountdownDisplay.barHeight, 0.004),
                                    at: Vec3(0, CountdownDisplay.barY, 0.003), material: groove))
        // Deux boutons de laiton sur le dessus : c'est ce qu'on voit le mieux d'en haut.
        face.addChildNode(Build.cylinder(radius: 0.022, height: 0.014, at: Vec3(0.17, 0.195, -0.025), material: brass))
        face.addChildNode(Build.cylinder(radius: 0.014, height: 0.01, at: Vec3(0.105, 0.193, -0.025), material: brass))

        // Les chiffres : huit cases au plus (« 12:34:56 »), chacune un petit plan dont on change la matière.
        face.addChildNode(glow)
        digits.simdPosition = Vec3(0, CountdownDisplay.digitsY, 0.007)
        glow.addChildNode(digits)
        // Ni chiffre ni place ici : tout ce qui change ensuite (matière, taille, case cachée) n'est écrit que sur le fil
        // du rendu, à la première image (`show`, `arrange`). Écrit ici, sur le fil principal, puis là-bas, c'est la
        // valeur d'ici qui arrivait parfois la dernière : un minuteur lancé en cours de route restait sans chiffres.
        for _ in 0..<8 {
            // Un point, le temps d'être rangée : `arrange` lui donne sa taille.
            let plane = SCNPlane(width: 0.0001, height: 0.0001)
            let tile = SCNNode(geometry: plane)
            tile.castsShadow = false
            digits.addChildNode(tile)
            tiles.append(tile)
            planes.append(plane)
        }
        glow.addChildNode(fill)
    }

    func layout(_ anchors: RoomAnchors) {
        settle(anchors)
    }

    // MARK: Vivre

    func update(_ frame: RoomFrame) {
        let left: TimeInterval
        if let endsAt {
            left = max(0, endsAt.timeIntervalSinceNow)
        } else {
            left = max(0, frozenRemaining ?? 0)
        }

        // Les chiffres : la seconde entamée compte (on lit « 05:00 » au départ et « 00:00 » pile à la fin).
        let whole: Double = (left - 0.001).rounded(.up)
        let seconds: Int = Int(min(359_999, max(0, whole)))
        if seconds != shownSeconds {
            shownSeconds = seconds
            show(seconds)
        }

        // La barre suit en continu.
        let fraction: Float = total > 0 ? Float(min(1, left / total)) : 0
        if abs(fraction - shownFraction) > 0.0004 {
            shownFraction = fraction
            setBar(fraction)
        }

        // Les dix dernières secondes : un battement doux à chaque seconde.
        var beat: Float = 1
        if endsAt != nil, left > 0, left <= 10 {
            let since: Double = max(0, Double(seconds) - left)
            beat = 1 + 0.07 * Float(exp(-5 * since))
        }
        if beat != shownBeat {
            shownBeat = beat
            digits.simdScale = Vec3(repeating: beat)
        }

        // Ça sonne : on clignote. En pause ou après la fin : en veilleuse.
        var level: Float = 1
        if ringing {
            let cycle: Double = frame.time.truncatingRemainder(dividingBy: 0.7)
            level = cycle < 0.42 ? 1 : 0.1
        } else if endsAt == nil {
            level = 0.55
        }
        if level != shownLevel {
            shownLevel = level
            glow.opacity = CGFloat(level)
        }
    }

    /// Écrit ce temps sur les cases : `MM:SS`, `H:MM:SS` ou `HH:MM:SS`.
    private func show(_ seconds: Int) {
        let h: Int = seconds / 3600
        let m: Int = (seconds % 3600) / 60
        let s: Int = seconds % 60
        var n = 0
        if h > 0 {
            if h >= 10 {
                glyphs[n] = (h / 10) % 10
                n += 1
            }
            glyphs[n] = h % 10
            n += 1
            glyphs[n] = CountdownDisplay.colon
            n += 1
        }
        glyphs[n] = m / 10
        n += 1
        glyphs[n] = m % 10
        n += 1
        glyphs[n] = CountdownDisplay.colon
        n += 1
        glyphs[n] = s / 10
        n += 1
        glyphs[n] = s % 10
        n += 1
        for i in 0..<n where shown[i] != glyphs[i] {
            shown[i] = glyphs[i]
            planes[i].firstMaterial = CountdownDisplay.faces[glyphs[i]]
        }
        // Le nombre de cases ne change qu'en passant une heure : c'est seulement là qu'on les replace.
        if n != count {
            count = n
            arrange()
        }
    }

    /// Range les cases utiles côte à côte, centrées, à la plus grande taille qui tient dans l'écran.
    private func arrange() {
        var units: Float = 0
        for i in 0..<count {
            units += glyphs[i] == CountdownDisplay.colon ? CountdownDisplay.colonCell : CountdownDisplay.digitCell
        }
        let height: Float = min(CountdownDisplay.digitHeight, CountdownDisplay.rowWidth / max(1, units))
        var x: Float = -units * height / 2
        for i in 0..<tiles.count {
            let tile = tiles[i]
            guard i < count else {
                tile.isHidden = true
                continue
            }
            let cell: Float = glyphs[i] == CountdownDisplay.colon ? CountdownDisplay.colonCell : CountdownDisplay.digitCell
            let width: Float = cell * height
            tile.simdPosition = Vec3(x + width / 2, 0, 0)
            planes[i].width = CGFloat(width)
            planes[i].height = CGFloat(height)
            tile.isHidden = false
            x += width
        }
    }

    /// La barre : pleine à 1, vide à 0 ; ce qui reste est calé à gauche.
    private func setBar(_ fraction: Float) {
        let part: Float = max(0.001, min(1, fraction))
        fill.simdScale = Vec3(part, 1, 1)
        fill.simdPosition = Vec3(-CountdownDisplay.barWidth / 2 * (1 - part), CountdownDisplay.barY, CountdownDisplay.barZ)
        fill.isHidden = fraction <= 0.001
    }

    // MARK: Les images

    /// Une matière unie qui ne dépend pas des lampes. Elle passe par une image, comme les chiffres : le fond des cases
    /// et l'écran ont ainsi exactement la même couleur à l'arrivée.
    private static func flat(_ color: UIColor) -> SCNMaterial {
        let image = Paint.draw(width: 8, height: 8) { c, size in
            c.setFillColor(color.cgColor)
            c.fill(CGRect(origin: .zero, size: size))
        }
        return Paint.image(image, lit: false)
    }

    private static func digitFont(size: CGFloat) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: .bold)
        if let rounded = base.fontDescriptor.withDesign(.rounded) {
            return UIFont(descriptor: rounded, size: size)
        }
        return base
    }

    /// L'image d'une case : un chiffre (0 à 9) ou les deux-points (10), ambre sur le fond de l'écran, avec un halo.
    private static func drawGlyph(_ index: Int) -> UIImage {
        let wide: Int = index < 10 ? 168 : 72
        return Paint.draw(width: wide, height: 240) { c, size in
            c.setFillColor(CountdownDisplay.screenColor.cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            c.setShadow(offset: .zero, blur: 14, color: CountdownDisplay.amber.withAlphaComponent(0.7).cgColor)
            if index < 10 {
                let text = String(index) as NSString
                var font: UIFont = CountdownDisplay.digitFont(size: 245)
                var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: CountdownDisplay.amber]
                var measured: CGSize = text.size(withAttributes: attributes)
                // Le chiffre doit tenir dans sa case, halo compris.
                let room: CGFloat = size.width - 22
                if measured.width > room {
                    font = CountdownDisplay.digitFont(size: 245 * room / measured.width)
                    attributes[.font] = font
                    measured = text.size(withAttributes: attributes)
                }
                // Centré sur la hauteur des capitales, pas sur la ligne entière.
                let x: CGFloat = (size.width - measured.width) / 2
                let y: CGFloat = size.height / 2 + font.capHeight / 2 - font.ascender
                text.draw(at: CGPoint(x: x, y: y), withAttributes: attributes)
            } else {
                c.setFillColor(CountdownDisplay.amber.cgColor)
                let radius: CGFloat = 15
                let heights: [CGFloat] = [0.34, 0.66]
                for k in heights {
                    c.fillEllipse(in: CGRect(x: size.width / 2 - radius, y: size.height * k - radius, width: radius * 2, height: radius * 2))
                }
            }
        }
    }
}
