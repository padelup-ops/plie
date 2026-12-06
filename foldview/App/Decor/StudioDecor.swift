import Projection
import SceneKit
import UIKit
import simd

/// La scène vide : un plateau sombre, gradué au centimètre, avec un présentoir au milieu. Rien d'autre.
///
/// Elle est faite pour montrer les modèles 3D importés : ils y sont plus grands qu'ailleurs (`showcase`), sous une
/// lampe qui tombe d'en haut, et l'horloge se range au fond. Le sol sombre se confond avec le bord de l'écran : ce
/// qui est posé dessus semble flotter. Sur l'iPhone Duo plié, le présentoir est sur la pliure, à cheval sur les
/// deux moitiés. Les graduations donnent l'échelle et la profondeur d'un coup d'œil.
final class StudioDecor: Decor {
    let node = SCNNode()
    let showcase: Float = 1.8

    private var lamp: SCNNode?
    private var light = RoomLight()

    private static let paper = UIColor(hex: 0xEDE7DB)
    /// L'orange de la trotteuse.
    private static let signal = UIColor(hex: 0xF0591A)

    // Les images sont dessinées une fois pour toutes. Chacune couvre un carré de 5 cm.
    private static let floorImage = StudioDecor.drawGraduation(ground: UIColor(hex: 0x1C1A16), lines: 0.07, marks: 0.38, border: 0.16)
    private static let wallImage = StudioDecor.drawGraduation(ground: UIColor(hex: 0x131210), lines: 0, marks: 0.15, border: 0.05)

    /// La profondeur du présentoir sur le sol (voir `RoomAnchors.floor`) : sur la pliure de l'iPhone Duo, sinon au milieu.
    static func seat(_ anchors: RoomAnchors) -> Float { anchors.folded ? 0.46 : 0.5 }

    // MARK: Construire

    func layout(_ anchors: RoomAnchors) {
        node.childNodes.forEach { $0.removeFromParentNode() }
        lamp = nil
        let b = anchors.box
        guard b.width > 0.005, b.depth > 0.005, b.height > 0.005 else { return }
        let u = anchors.unit

        let wall = Paint.image(StudioDecor.wallImage, tile: true)
        node.addChildNode(Build.shell(anchors, floor: Paint.image(StudioDecor.floorImage, tile: true), back: wall, sides: wall, tile: 0.05))

        // Le présentoir : un disque laqué, bas, cerclé d'un filet orange.
        let center = anchors.floor(0.5, StudioDecor.seat(anchors))
        let radius: Float = u * 0.46, height: Float = u * 0.014
        let stand = SCNNode()
        stand.simdPosition = center
        stand.addChildNode(Build.cylinder(radius: radius, height: height, at: Vec3(0, height / 2, 0),
                                          material: Paint.gloss(UIColor(hex: 0x100F0D), shine: 0.35)))
        let rim = SCNTorus(ringRadius: CGFloat(radius), pipeRadius: CGFloat(u * 0.005))
        rim.ringSegmentCount = 96
        rim.materials = [Paint.glow(StudioDecor.signal)]
        let rimNode = SCNNode(geometry: rim)
        rimNode.simdPosition = Vec3(0, height, 0)
        rimNode.castsShadow = false
        stand.addChildNode(rimNode)

        // Autour, soixante traits comme sur un cadran : un long toutes les cinq minutes.
        let ink = Paint.glow(UIColor(hex: 0x6E6A62))
        let marks = SCNNode()
        for i in 0..<60 {
            let long = i % 5 == 0
            let length: Float = u * (long ? 0.05 : 0.025)
            let angle: Float = Float(i) / 60 * 2 * .pi
            let reach: Float = radius + u * 0.04 + length / 2
            let tick = Build.box(Vec3(u * (long ? 0.008 : 0.005), u * 0.002, length),
                                 at: Vec3(sin(angle) * reach, u * 0.001, cos(angle) * reach), material: ink)
            tick.simdEulerAngles = Vec3(0, angle, 0)
            tick.castsShadow = false
            marks.addChildNode(tick)
        }
        stand.addChildNode(marks.flat())
        node.addChildNode(stand)

        // La lampe : elle tombe d'en haut, un peu de devant, et dessine un rond de lumière sur le présentoir.
        let bulb = SCNLight()
        bulb.type = .spot
        bulb.color = UIColor(hex: 0xFFF1DC)
        bulb.spotInnerAngle = 16
        bulb.spotOuterAngle = 60
        bulb.attenuationStartDistance = CGFloat(u * 1.5)
        bulb.attenuationEndDistance = CGFloat(u * 7)
        bulb.castsShadow = false
        let holder = SCNNode()
        holder.light = bulb
        node.addChildNode(holder)
        holder.simdPosition = center + Vec3(0, u * 2.3, u * 0.6)
        holder.simdLook(at: center + Vec3(0, u * 0.25, 0))
        lamp = holder

        apply(light)
    }

    // MARK: Où poser les objets

    func spots(_ anchors: RoomAnchors) -> [Slot: Placement] {
        // Le présentoir reste libre : l'horloge se range au fond, les compagnons sur les côtés. Sur un écran étroit et
        // haut (un iPhone tenu droit), le modèle cacherait le fond : l'horloge passe devant, au pied de l'écran, comme
        // le cartel d'une vitrine.
        let tall: Bool = !anchors.folded && anchors.height > anchors.width * 1.4
        return [
            .clock: tall ? .floor(0.5, 0.21, scale: 0.44) : .floor(0.2, 0.88, scale: 0.62),
            .aquarium: .floor(0.82, 0.9, scale: 0.8),
            .character: .floor(0.84, 0.6, scale: 0.85),
        ]
    }

    // MARK: Vivre

    func apply(_ light: RoomLight) {
        self.light = light
        // Plus la pièce est sombre, plus la lampe compte.
        let dark = max(0, min(1, 1.1 - light.brightness))
        lamp?.light?.intensity = CGFloat(650 + 900 * dark)
    }

    func update(_ frame: RoomFrame) {}

    // MARK: Les images

    /// Un carré de 5 cm : un fond uni, une ligne fine et une petite croix tous les centimètres, un trait au bord.
    /// `lines`, `marks`, `border` : l'opacité de chacun (0 : absent).
    private static func drawGraduation(ground: UIColor, lines: CGFloat, marks: CGFloat, border: CGFloat) -> UIImage {
        Paint.draw(width: 512, height: 512) { c, size in
            c.setFillColor(ground.cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            let step = size.width / 5
            if lines > 0 {
                c.setStrokeColor(StudioDecor.paper.withAlphaComponent(lines).cgColor)
                c.setLineWidth(2)
                for i in 1..<5 {
                    let p = CGFloat(i) * step
                    c.move(to: CGPoint(x: p, y: 0)); c.addLine(to: CGPoint(x: p, y: size.height))
                    c.move(to: CGPoint(x: 0, y: p)); c.addLine(to: CGPoint(x: size.width, y: p))
                }
                c.strokePath()
            }
            if marks > 0 {
                c.setStrokeColor(StudioDecor.paper.withAlphaComponent(marks).cgColor)
                c.setLineWidth(2.5)
                let arm: CGFloat = 9
                for i in 0...5 {
                    for j in 0...5 {
                        let x = CGFloat(i) * step, y = CGFloat(j) * step
                        c.move(to: CGPoint(x: x - arm, y: y)); c.addLine(to: CGPoint(x: x + arm, y: y))
                        c.move(to: CGPoint(x: x, y: y - arm)); c.addLine(to: CGPoint(x: x, y: y + arm))
                    }
                }
                c.strokePath()
            }
            if border > 0 {
                // La moitié du trait est sur le carré voisin.
                c.setStrokeColor(StudioDecor.paper.withAlphaComponent(border).cgColor)
                c.setLineWidth(5)
                c.stroke(CGRect(origin: .zero, size: size))
            }
        }
    }
}
