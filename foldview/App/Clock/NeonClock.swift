import Projection
import SceneKit
import UIKit
import simd

/// L'horloge néon : des chiffres à sept segments en tubes lumineux, roses pour les heures, cyan pour les minutes,
/// montés sur une plaque sombre penchée en arrière. Les deux-points battent à chaque seconde ; deux petites lampes
/// colorées font le halo sur la plaque et sur le sol.
///
/// Un segment éteint est simplement caché : on ne touche aux tubes que lorsqu'un chiffre change. La date et
/// « AM »/« PM » sont de petits textes lumineux sous les chiffres, refaits seulement quand ils changent.
final class NeonClock: ClockFace {
    let node = SCNNode()
    var placement: Placement?
    var options = ClockOptions() {
        didSet { if oldValue != options { rebuild() } }
    }

    /// Un chiffre : ses sept tubes, dans l'ordre habituel (a en haut, puis b, c, d, e, f en tournant, g au milieu).
    private final class Digit {
        var segments: [SCNNode] = []
        /// Les tubes allumés, un bit par segment. −1 : rien encore.
        var mask: Int = -1
    }

    /// Les segments allumés pour chaque chiffre : bit 0 pour a, jusqu'au bit 6 pour g.
    private static let masks: [Character: Int] = ["0": 0x3F, "1": 0x06, "2": 0x5B, "3": 0x4F, "4": 0x66,
                                                  "5": 0x6D, "6": 0x7D, "7": 0x07, "8": 0x7F, "9": 0x6F]
    /// L'inclinaison de la plaque vers l'arrière, en radians.
    private static let lean: Float = 0.24
    /// Jusqu'où portent les lampes du halo, dans l'unité de l'horloge.
    private static let reach: Float = 0.55

    private static let pinkTone = UIColor(hex: 0xFF4FA0)
    private static let cyanTone = UIColor(hex: 0x3BE3F2)
    private static let pink: SCNMaterial = Paint.glow(NeonClock.pinkTone)
    private static let cyan: SCNMaterial = Paint.glow(NeonClock.cyanTone)
    private static let pale: SCNMaterial = Paint.glow(UIColor(hex: 0xFFE6F3))
    private static let script: UIFont = UIFont.systemFont(ofSize: 10, weight: .semibold)

    private var digits: [Digit] = []
    /// La plaque penchée : les tubes et les textes s'y accrochent, dans son repère (face vers +z).
    private var board = SCNNode()
    private var colons = SCNNode()
    /// L'éclat des deux-points, de 0 à 1. −1 : rien encore.
    private var beat: Double = -1
    /// L'heure affichée, en secondes depuis minuit. −1 : rien encore.
    private var stamp: Int = -1
    /// Où s'écrivent la date et « AM »/« PM » sur la plaque.
    private var lineY: Float = 0
    private var lineZ: Float = 0
    private var suffixX: Float = 0
    private var dateNode: SCNNode?
    private var dateShown: String = ""
    private var suffixNode: SCNNode?
    private var suffixShown: String = ""

    /// Les lampes vivent dans un repère remis à l'échelle 1 : leur portée se règle en mètres, quelle que soit la
    /// taille donnée à l'horloge.
    private let lampRig = SCNNode()
    private var lamps: [(node: SCNNode, home: Vec3)] = []
    /// Combien de mètres vaut l'unité de l'horloge, là où elle est posée.
    private var size: Float = 0.07

    init() {
        rebuild()
    }

    // MARK: RoomFeature

    func layout(_ anchors: RoomAnchors) {
        settle(anchors)
        let spot: Placement = placement ?? anchors.spot(slot)
        size = max(0.0001, anchors.unit * spot.scale)
        placeLamps()
    }

    func update(_ frame: RoomFrame) {
        let reading: ClockReading = ClockSource.now()
        let second: Int = options.showSeconds ? reading.second : 0
        let now: Int = (reading.hour * 60 + reading.minute) * 60 + second
        if now != stamp {
            stamp = now
            show(reading)
        }
        // Les deux-points battent : pleins au début de chaque seconde, faibles au milieu. Une heure figée a une
        // fraction nulle : ils restent pleins.
        let level: Double = 0.3 + 0.35 * (1 + cos(reading.fraction * 2 * Double.pi))
        if abs(level - beat) > 0.004 {
            beat = level
            colons.opacity = CGFloat(level)
        }
    }

    // MARK: Construire

    /// Refait toute l'horloge d'après les options. Rare : seulement quand l'utilisateur touche à un réglage.
    private func rebuild() {
        node.childNodes.forEach { $0.removeFromParentNode() }
        lampRig.childNodes.forEach { $0.removeFromParentNode() }
        digits = []
        lamps = []
        beat = -1
        stamp = -1
        dateNode = nil
        suffixNode = nil
        dateShown = ""
        suffixShown = ""

        // Avec les secondes, six chiffres plus petits tiennent dans la même largeur.
        let count: Int = options.showSeconds ? 6 : 4
        let k: Float = options.showSeconds ? 0.72 : 1
        let w: Float = 0.1 * k
        let h: Float = 0.19 * k
        /// Le rayon des tubes.
        let r: Float = options.showSeconds ? 0.0085 : 0.0105
        /// L'écart entre les deux chiffres d'une paire, puis entre deux paires.
        let inner: Float = 0.036 * k
        let outer: Float = 0.075 * k
        let pairs: Int = count / 2
        let rowW: Float = Float(count) * w + Float(pairs) * inner + Float(pairs - 1) * outer
        // Sous les chiffres, une ligne pour la date et « AM »/« PM » : seulement s'il y a quelque chose à y écrire.
        let hasLine: Bool = options.showDate || !options.use24Hour
        let lineH: Float = hasLine ? 0.055 : 0
        let margin: Float = 0.04
        let plateW: Float = rowW + 0.07
        let plateH: Float = lineH + margin + h + margin
        let plateT: Float = 0.012
        let rowY: Float = lineH + margin + h / 2
        /// L'axe des tubes, juste devant la plaque.
        let tubeZ: Float = plateT / 2 + r + 0.002
        lineY = margin * 0.5 + lineH * 0.5
        lineZ = plateT / 2 + 0.004
        suffixX = rowW / 2 - 0.035

        // Le support : un socle bas et la plaque, qui en sort en penchant en arrière.
        let lean: Float = NeonClock.lean
        let base = Build.box(Vec3(plateW, 0.022, 0.11), at: Vec3(0, 0.011, 0), material: Paint.gloss(UIColor(hex: 0x17141D), shine: 0.5),
                             chamfer: 0.006)
        base.castsShadow = true
        node.addChildNode(base)
        board = SCNNode()
        board.simdPosition = Vec3(0, 0.018, 0.012)
        board.simdEulerAngles = Vec3(-lean, 0, 0)
        node.addChildNode(board)
        let plate = Build.box(Vec3(plateW - 0.02, plateH, plateT), at: Vec3(0, plateH / 2, 0), material: Paint.matte(UIColor(hex: 0x2A2333)),
                              chamfer: 0.004)
        plate.castsShadow = true
        board.addChildNode(plate)

        // Les tubes : un seul cylindre arrondi par couleur et par sens, partagé par tous les segments.
        /// La longueur d'un tube couché, puis debout : ils s'arrêtent juste avant de se toucher aux coins.
        let across: Float = w - 4.4 * r
        let upright: Float = h / 2 - 3.4 * r
        let ex: Float = w / 2 - r
        let ey: Float = h / 2 - r
        // Les sept segments : où est le milieu du tube, et s'il est couché.
        let places: [(at: Vec3, flat: Bool)] = [
            (Vec3(0, ey, 0), true), (Vec3(ex, ey / 2, 0), false), (Vec3(ex, -ey / 2, 0), false), (Vec3(0, -ey, 0), true),
            (Vec3(-ex, -ey / 2, 0), false), (Vec3(-ex, ey / 2, 0), false), (Vec3(0, 0, 0), true),
        ]
        let paints: [SCNMaterial] = [NeonClock.pink, NeonClock.cyan, NeonClock.pink]
        var flats: [SCNGeometry] = []
        var stands: [SCNGeometry] = []
        for paint in paints {
            flats.append(NeonClock.tube(radius: r, length: across, material: paint))
            stands.append(NeonClock.tube(radius: r, length: upright, material: paint))
        }

        colons = SCNNode()
        board.addChildNode(colons)
        var x: Float = -rowW / 2
        for i in 0..<count {
            let pair: Int = min(i / 2, paints.count - 1)
            let digit = Digit()
            let holder = SCNNode()
            holder.simdPosition = Vec3(x + w / 2, rowY, tubeZ)
            for place in places {
                let segment = SCNNode(geometry: place.flat ? flats[pair] : stands[pair])
                segment.simdPosition = place.at
                if place.flat { segment.simdEulerAngles = Vec3(0, 0, Float.pi / 2) }
                // Un tube allumé ne fait pas d'ombre.
                segment.castsShadow = false
                segment.isHidden = true
                holder.addChildNode(segment)
                digit.segments.append(segment)
            }
            board.addChildNode(holder)
            digits.append(digit)
            x += w
            if i % 2 == 0 {
                x += inner
            } else if i < count - 1 {
                for side in [-1, 1] as [Float] {
                    let dot = Build.sphere(radius: r * 1.25, at: Vec3(x + outer / 2, rowY + side * h * 0.17, tubeZ), material: NeonClock.pale)
                    dot.castsShadow = false
                    colons.addChildNode(dot)
                }
                x += outer
            }
        }

        // Le halo : une lampe rose devant les heures, une cyan devant les minutes.
        let glowY: Float = 0.018 + rowY * cos(lean)
        node.addChildNode(lampRig)
        let halos: [(tone: UIColor, side: Float)] = [(NeonClock.pinkTone, -1), (NeonClock.cyanTone, 1)]
        for halo in halos {
            let home = Vec3(halo.side * rowW * 0.27, glowY, 0.09)
            let lamp = Build.lamp(color: halo.tone, intensity: 450, reach: NeonClock.reach * size, at: home * size)
            lampRig.addChildNode(lamp)
            lamps.append((node: lamp, home: home))
        }
        placeLamps()

        // L'heure du moment.
        show(ClockSource.now())
    }

    /// Un tube : un cylindre aux bouts ronds, debout (on le couche en tournant son nœud). Peu de facettes : il est petit.
    private static func tube(radius: Float, length: Float, material: SCNMaterial) -> SCNGeometry {
        let capsule = SCNCapsule(capRadius: CGFloat(radius), height: CGFloat(max(length, radius * 2)))
        capsule.radialSegmentCount = 12
        capsule.heightSegmentCount = 1
        capsule.capSegmentCount = 5
        capsule.materials = [material]
        return capsule
    }

    /// Remet les lampes à leur place et à leur portée, en mètres (voir `lampRig`).
    private func placeLamps() {
        lampRig.simdScale = Vec3(repeating: 1 / size)
        let far: Float = NeonClock.reach * size
        for lamp in lamps {
            lamp.node.simdPosition = lamp.home * size
            lamp.node.light?.attenuationStartDistance = CGFloat(far * 0.25)
            lamp.node.light?.attenuationEndDistance = CGFloat(far)
        }
    }

    // MARK: Afficher

    /// Allume les bons segments et met les textes à jour.
    private func show(_ reading: ClockReading) {
        var text: String = reading.hourText(options)
        // Sur 12 heures, « 9 » laisse le premier chiffre éteint.
        if text.count < 2 { text = " " + text }
        text += reading.minuteText
        if options.showSeconds { text += reading.secondText }
        var index: Int = 0
        for symbol in text {
            if index < digits.count { light(digits[index], NeonClock.masks[symbol] ?? 0) }
            index += 1
        }

        let suffix: String = reading.suffix(options) ?? ""
        if suffix != suffixShown {
            suffixShown = suffix
            suffixNode?.removeFromParentNode()
            suffixNode = nil
            if !suffix.isEmpty {
                suffixNode = write(suffix, height: 0.03, at: Vec3(suffixX, lineY, lineZ), material: NeonClock.pink)
            }
        }
        let date: String = options.showDate ? reading.dateText : ""
        if date != dateShown {
            dateShown = date
            dateNode?.removeFromParentNode()
            dateNode = nil
            if !date.isEmpty {
                // La date se pousse un peu à gauche quand « AM »/« PM » occupe le bout de la ligne.
                let dateX: Float = suffix.isEmpty ? 0 : -0.04
                dateNode = write(date, height: 0.03, at: Vec3(dateX, lineY, lineZ), material: NeonClock.cyan)
            }
        }
    }

    private func light(_ digit: Digit, _ mask: Int) {
        guard mask != digit.mask else { return }
        digit.mask = mask
        for (i, segment) in digit.segments.enumerated() {
            segment.isHidden = (mask & (1 << i)) == 0
        }
    }

    /// Un petit texte lumineux posé sur la plaque, centré en `center`.
    private func write(_ string: String, height: Float, at center: Vec3, material: SCNMaterial) -> SCNNode {
        let text = Build.text(string, height: height, depth: 0.006, font: NeonClock.script, material: material)
        text.simdPosition = center
        for child in text.childNodes { child.castsShadow = false }
        board.addChildNode(text)
        return text
    }
}
