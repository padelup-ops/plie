import Foundation
import Projection
import SceneKit
import UIKit
import simd

/// Le minuteur du mode concentration, posé dans la pièce : un sablier-anneau. Un cadran rond penché en arrière sur un
/// petit socle ; autour, un anneau de quarante-huit touches en relief qui s'enfoncent une à une, dans le sens des
/// aiguilles d'une montre, à mesure que le temps passe (ce qui reste allumé, c'est ce qui reste à faire) ; au centre,
/// les minutes et les secondes ; devant, sur le socle, une bille par séance du cycle. Tomate pendant le travail,
/// menthe pendant la pause.
///
/// Construit dans son repère « unité » (voir `RoomAnchors.transform`) : pieds à l'origine, face vers +z, dans une boîte
/// d'environ 0,36 de large, 0,30 de haut et 0,2 de profondeur. Le pupitre (`FocusDesk`) règle ses propriétés ; il
/// calcule lui-même le temps qui reste à chaque image, sans rien allouer.
final class FocusDisplay: Placeable {
    let node = SCNNode()
    let slot: Slot = .focus
    var placement: Placement?

    // MARK: Ce que règle le pupitre (sur le fil du rendu, une fois l'objet dans la pièce)

    var phase: FocusDesk.Phase = .work
    /// La fin de la phase en cours. `nil` : le temps est figé (voir `frozenRemaining`).
    var endsAt: Date?
    /// En pause : le temps qu'il reste, figé.
    var frozenRemaining: TimeInterval?
    /// La durée entière de la phase, en secondes.
    var total: TimeInterval = 25 * 60
    /// Le numéro de la séance en cours dans le cycle, à partir de 1.
    var round: Int = 1
    /// Le nombre de séances du cycle.
    var rounds: Int = 4

    // MARK: Les mesures (en unités : 1 = le petit côté de la pièce)

    /// Le nombre de touches de l'anneau.
    private static let count: Int = 48
    /// Le rayon du milieu de l'anneau.
    private static let ringRadius: Float = 0.117
    /// L'épaisseur d'une touche pleine, et la part qu'il en reste une fois enfoncée.
    private static let depth: Float = 0.034
    private static let sunk: Float = 0.22
    /// De combien l'objet penche en arrière, en radians (15°) : le spectateur le regarde d'en haut.
    private static let lean: Float = 0.26

    // MARK: Les couleurs

    private static let warm = UIColor(hex: 0xF25C41)
    private static let warmGlow = UIColor(hex: 0x61251A)
    private static let cool = UIColor(hex: 0x5FD6A8)
    private static let coolGlow = UIColor(hex: 0x265643)

    // MARK: Les pièces

    /// La matière de tout ce qui est allumé (touches pleines, billes faites) : elle change de couleur avec la phase.
    private let lit: SCNMaterial = FocusDisplay.makeLit()
    /// Deux formes partagées par les touches : pleine et enfoncée. On passe de l'une à l'autre sans rien créer.
    private let litBox: SCNBox = FocusDisplay.makeSegment()
    private let spentBox: SCNBox = FocusDisplay.makeSegment()
    private let beadOn: SCNSphere = FocusDisplay.makeBead()
    private let beadOff: SCNSphere = FocusDisplay.makeBead()
    private let readout = SCNNode()
    private let beadRow = SCNNode()
    private var segments: [SCNNode] = []
    /// Le centre de chaque touche, dans le plan de l'anneau.
    private var spots: [Vec2] = []
    /// Les matières des quatre chiffres : minutes (dizaines, unités), secondes (dizaines, unités).
    private var faces: [SCNMaterial] = []
    private var beads: [SCNNode] = []

    // MARK: Ce qui est affiché en ce moment

    private var shownPhase: FocusDesk.Phase?
    private var shownSpent: Int = -1
    private var shownSecond: Int = -1
    private var shownDigits: [Int] = [-1, -1, -1, -1]
    private var shownRound: Int = -1
    private var shownRounds: Int = -1
    private var beadsPhase: FocusDesk.Phase?
    private var dimmed = false

    // Les images des chiffres sont dessinées une fois pour toutes.
    private static let digits: [UIImage] = FocusDisplay.drawDigits()
    private static let colon: UIImage = FocusDisplay.drawColon()

    init() {
        litBox.materials = [lit]
        spentBox.materials = [Paint.matte(UIColor(hex: 0x4A4F5C))]
        beadOn.materials = [lit]
        beadOff.materials = [Paint.matte(UIColor(hex: 0x4A4F5C))]
        build()
    }

    // MARK: Construire

    private func build() {
        let cream: SCNMaterial = Paint.gloss(UIColor(hex: 0xEFE7DA), shine: 0.35)
        let dark: SCNMaterial = Paint.matte(UIColor(hex: 0x2A2D36))
        let quarter: Float = .pi / 2

        // Le socle, et derrière, la cale contre laquelle le cadran s'appuie
        node.addChildNode(Build.box(Vec3(0.36, 0.03, 0.19), at: Vec3(0, 0.015, -0.02), material: cream, chamfer: 0.008))
        let prop: SCNNode = Build.box(Vec3(0.07, 0.09, 0.05), at: Vec3(0, 0.075, -0.06), material: cream, chamfer: 0.008)
        prop.castsShadow = false
        node.addChildNode(prop)

        // La tête : tout ce qui penche. Elle pivote autour de son pied, posé sur le socle.
        let head = SCNNode()
        head.simdPosition = Vec3(0, 0.028, 0)
        head.simdEulerAngles = Vec3(-FocusDisplay.lean, 0, 0)
        node.addChildNode(head)
        // Le plan de l'anneau : l'origine au centre, z vers le spectateur.
        let face = SCNNode()
        face.simdPosition = Vec3(0, 0.138, 0)
        head.addChildNode(face)

        // Le fond, le cerclage et le cadran du milieu
        let plate: SCNNode = Build.cylinder(radius: 0.135, height: 0.016, at: Vec3(0, 0, -0.008), material: dark)
        plate.simdEulerAngles = Vec3(quarter, 0, 0)
        face.addChildNode(plate)
        let tube = SCNTube(innerRadius: 0.134, outerRadius: 0.142, height: 0.044)
        tube.materials = [cream]
        let bezel = SCNNode(geometry: tube)
        bezel.simdPosition = Vec3(0, 0, 0.006)
        bezel.simdEulerAngles = Vec3(quarter, 0, 0)
        face.addChildNode(bezel)
        let dial: SCNNode = Build.cylinder(radius: 0.100, height: 0.018, at: Vec3(0, 0, 0.009),
                                           material: Paint.gloss(UIColor(hex: 0x15171D), shine: 0.25))
        dial.simdEulerAngles = Vec3(quarter, 0, 0)
        dial.castsShadow = false
        face.addChildNode(dial)

        // L'anneau : les touches partent du haut et tournent dans le sens des aiguilles d'une montre.
        let n: Int = FocusDisplay.count
        segments.reserveCapacity(n)
        spots.reserveCapacity(n)
        for i in 0..<n {
            let angle: Float = (Float(i) + 0.5) / Float(n) * 2 * .pi
            let spot = Vec2(sin(angle) * FocusDisplay.ringRadius, cos(angle) * FocusDisplay.ringRadius)
            let segment = SCNNode(geometry: litBox)
            segment.simdPosition = Vec3(spot.x, spot.y, FocusDisplay.depth / 2)
            // Le grand côté de la touche suit le rayon.
            segment.simdEulerAngles = Vec3(0, 0, -angle)
            segment.castsShadow = false
            face.addChildNode(segment)
            segments.append(segment)
            spots.append(spot)
        }

        // Les chiffres : quatre petits pans et les deux points, juste devant le cadran.
        readout.simdPosition = Vec3(0, 0, 0.0195)
        face.addChildNode(readout)
        let places: [Float] = [-0.062, -0.026, 0.026, 0.062]
        for x in places {
            let material: SCNMaterial = FocusDisplay.makeGlyphMaterial(FocusDisplay.digits[0])
            readout.addChildNode(FocusDisplay.makeGlyph(width: 0.036, material: material, at: x))
            faces.append(material)
        }
        readout.addChildNode(FocusDisplay.makeGlyph(width: 0.016, material: FocusDisplay.makeGlyphMaterial(FocusDisplay.colon), at: 0))

        // Les billes du cycle, en rang sur le devant du socle
        beadRow.simdPosition = Vec3(0, 0.037, 0.056)
        node.addChildNode(beadRow)
    }

    private static func makeLit() -> SCNMaterial {
        // Brillante, et un peu lumineuse d'elle-même : l'anneau se lit encore quand la pièce est sombre.
        let material: SCNMaterial = Paint.gloss(FocusDisplay.warm, shine: 0.55)
        material.emission.contents = FocusDisplay.warmGlow
        return material
    }

    private static func makeSegment() -> SCNBox {
        let box = SCNBox(width: 0.0118, height: 0.030, length: CGFloat(FocusDisplay.depth), chamferRadius: 0.0018)
        box.chamferSegmentCount = 2
        return box
    }

    private static func makeBead() -> SCNSphere {
        let ball = SCNSphere(radius: 0.011)
        ball.segmentCount = 16
        return ball
    }

    /// La matière d'un chiffre : il brille de lui-même, comme un afficheur, et laisse voir le cadran autour de lui.
    private static func makeGlyphMaterial(_ image: UIImage) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = image
        material.diffuse.mipFilter = .linear
        material.writesToDepthBuffer = false
        return material
    }

    private static func makeGlyph(width: CGFloat, material: SCNMaterial, at x: Float) -> SCNNode {
        let plane = SCNPlane(width: width, height: 0.058)
        plane.materials = [material]
        let glyph = SCNNode(geometry: plane)
        glyph.simdPosition = Vec3(x, 0, 0)
        glyph.castsShadow = false
        // Transparent : dessiné après le cadran.
        glyph.renderingOrder = 10
        return glyph
    }

    /// Refait le rang de billes : une par séance du cycle.
    private func rebuildBeads() {
        for bead in beads { bead.removeFromParentNode() }
        beads.removeAll()
        let n: Int = max(1, min(8, rounds))
        let gap: Float = 0.034
        for i in 0..<n {
            let bead = SCNNode(geometry: beadOff)
            let offset: Float = Float(i) - Float(n - 1) / 2
            bead.simdPosition = Vec3(offset * gap, 0, 0)
            bead.castsShadow = false
            beadRow.addChildNode(bead)
            beads.append(bead)
        }
        shownRounds = rounds
        shownRound = -1
    }

    // MARK: RoomFeature

    func layout(_ anchors: RoomAnchors) {
        settle(anchors)
    }

    func update(_ frame: RoomFrame) {
        if shownRounds != rounds { rebuildBeads() }
        if shownPhase != phase { applyPhase() }
        if shownRound != round || beadsPhase != phase { applyBeads() }

        // Le temps qui reste
        var left: TimeInterval = total
        if let frozen = frozenRemaining {
            left = frozen
        } else if let end = endsAt {
            left = end.timeIntervalSinceNow
        }
        let span: TimeInterval = max(1, total)
        left = max(0, min(span, left))

        // L'anneau : les touches du temps écoulé sont enfoncées, celle du moment s'enfonce peu à peu.
        let n: Int = FocusDisplay.count
        let gone: Double = (1 - left / span) * Double(n)
        let spent: Int = max(0, min(n, Int(gone)))
        if spent != shownSpent {
            var low: Int = 0
            var high: Int = n
            if shownSpent >= 0 {
                low = min(shownSpent, spent)
                high = min(n, max(shownSpent, spent) + 1)
            }
            for i in low..<high { setLevel(i, i < spent ? 0 : 1) }
            shownSpent = spent
        }
        if spent < n {
            let part: Float = Float(gone - Double(spent))
            setLevel(spent, 1 - part)
        }

        // Les chiffres ne changent qu'avec la seconde.
        let second: Int = Int(left.rounded(.up))
        if second != shownSecond {
            shownSecond = second
            let capped: Int = min(99 * 60 + 59, second)
            let minutes: Int = capped / 60
            let seconds: Int = capped % 60
            show(0, minutes / 10)
            show(1, minutes % 10)
            show(2, seconds / 10)
            show(3, seconds % 10)
        }

        // En pause, les chiffres respirent ; la bille de la séance en cours bat doucement tant que le temps file.
        let paused: Bool = frozenRemaining != nil
        if paused {
            let wave: Double = 0.5 + 0.5 * sin(frame.time * 3.2)
            readout.opacity = CGFloat(0.4 + 0.6 * wave)
            dimmed = true
        } else if dimmed {
            readout.opacity = 1
            dimmed = false
        }
        if phase == .work, round >= 1, round <= beads.count {
            var beat: Float = 0.74
            if !paused { beat += 0.1 * Float(sin(frame.time * 2.4)) }
            beads[round - 1].simdScale = Vec3(beat, beat, beat)
        }
    }

    // MARK: Mettre à jour

    /// La couleur de tout ce qui est allumé : chaude pour le travail, fraîche pour la pause.
    private func applyPhase() {
        shownPhase = phase
        let resting: Bool = phase == .rest
        lit.diffuse.contents = resting ? FocusDisplay.cool : FocusDisplay.warm
        lit.emission.contents = resting ? FocusDisplay.coolGlow : FocusDisplay.warmGlow
    }

    /// Les billes : pleines pour les séances faites, sombres pour celles à venir ; celle de la séance en cours est
    /// allumée mais plus petite (elle bat dans `update`).
    private func applyBeads() {
        shownRound = round
        beadsPhase = phase
        var done: Int = 0
        if phase == .work { done = round - 1 }
        if phase == .rest { done = round }
        for (i, bead) in beads.enumerated() {
            let on: Bool = i < done || (phase == .work && i == round - 1)
            let wanted: SCNGeometry = on ? beadOn : beadOff
            if bead.geometry !== wanted { bead.geometry = wanted }
            bead.simdScale = Vec3(1, 1, 1)
        }
    }

    /// Règle une touche : 1 = pleine, 0 = enfoncée, entre les deux = en train de s'enfoncer.
    private func setLevel(_ index: Int, _ level: Float) {
        let segment: SCNNode = segments[index]
        let wanted: SCNGeometry = level > 0.001 ? litBox : spentBox
        if segment.geometry !== wanted { segment.geometry = wanted }
        let clamped: Float = max(0, min(1, level))
        let scale: Float = FocusDisplay.sunk + (1 - FocusDisplay.sunk) * clamped
        let spot: Vec2 = spots[index]
        // Le dos de la touche reste contre le fond : elle s'aplatit vers lui.
        segment.simdScale = Vec3(1, 1, scale)
        segment.simdPosition = Vec3(spot.x, spot.y, FocusDisplay.depth * scale / 2)
    }

    /// Change un chiffre, s'il a changé : son image vient du cache.
    private func show(_ place: Int, _ digit: Int) {
        guard shownDigits[place] != digit else { return }
        shownDigits[place] = digit
        faces[place].diffuse.contents = FocusDisplay.digits[digit]
    }

    // MARK: Les images

    private static let ink = UIColor(hex: 0xFFF4E2)

    /// Les dix chiffres, en clair sur fond transparent.
    private static func drawDigits() -> [UIImage] {
        let plain = UIFont.systemFont(ofSize: 138, weight: .bold)
        var font: UIFont = plain
        if let rounded = plain.fontDescriptor.withDesign(.rounded) { font = UIFont(descriptor: rounded, size: 138) }
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: FocusDisplay.ink]
        var images: [UIImage] = []
        for digit in 0...9 {
            let text = NSString(string: String(digit))
            let image: UIImage = Paint.draw(width: 100, height: 160, opaque: false) { _, size in
                let box: CGSize = text.size(withAttributes: attributes)
                let at = CGPoint(x: (size.width - box.width) / 2, y: (size.height - box.height) / 2)
                text.draw(at: at, withAttributes: attributes)
            }
            images.append(image)
        }
        return images
    }

    /// Les deux points, à la hauteur du milieu des chiffres.
    private static func drawColon() -> UIImage {
        Paint.draw(width: 44, height: 160, opaque: false) { context, size in
            context.setFillColor(FocusDisplay.ink.cgColor)
            let radius: CGFloat = 9
            for y in [size.height / 2 - 24, size.height / 2 + 24] as [CGFloat] {
                context.fillEllipse(in: CGRect(x: size.width / 2 - radius, y: y - radius, width: radius * 2, height: radius * 2))
            }
        }
    }
}
