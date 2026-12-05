import Projection
import SceneKit
import UIKit
import simd

/// L'horloge à aiguilles : une pendulette de bureau. Un boîtier rond laqué, cerclé de laiton, monté sur un petit pied
/// de bois et penché en arrière ; un cadran ivoire aux repères en relief ; trois aiguilles sous un verre bombé.
///
/// Les aiguilles ne sont retouchées que lorsqu'elles ont à bouger : celle des heures une fois par minute, celle des
/// minutes une fois par seconde, la trotteuse (si on la demande) à chaque image, car elle glisse. La date se lit sur
/// une plaque de laiton au pied ; sur 12 heures, un petit guichet du cadran dit « AM » ou « PM ».
final class AnalogClock: ClockFace {
    let node = SCNNode()
    var placement: Placement?
    var options = ClockOptions() {
        didSet { if oldValue != options { rebuild() } }
    }

    /// L'inclinaison du cadran vers l'arrière, en radians.
    private static let lean: Float = 0.26
    /// La finesse des étiquettes : points d'image par unité de l'horloge.
    private static let density: Float = 2600

    private var hourHand = SCNNode()
    private var minuteHand = SCNNode()
    private var secondHand = SCNNode()
    /// Ce que montrent les aiguilles : −1 tant qu'elles n'ont pas été posées.
    private var hourKey: Int = -1
    private var minuteKey: Int = -1
    private var secondAngle: Double = -1
    /// La minute pour laquelle les textes ont été vérifiés.
    private var textKey: Int = -1
    private var dateFace: SCNMaterial?
    private var dateShown: String = ""
    private var suffixFace: SCNMaterial?
    private var suffixShown: String = ""

    init() {
        rebuild()
    }

    // MARK: RoomFeature

    func layout(_ anchors: RoomAnchors) {
        settle(anchors)
    }

    func update(_ frame: RoomFrame) {
        point(ClockSource.now())
    }

    // MARK: Afficher

    /// Met les aiguilles et les textes à l'heure, en ne touchant qu'à ce qui a changé.
    private func point(_ reading: ClockReading) {
        let hour: Int = (reading.hour % 12) * 60 + reading.minute
        if hour != hourKey {
            hourKey = hour
            hourHand.simdEulerAngles = Vec3(0, 0, -Float(reading.hourAngle))
        }
        let minute: Int = reading.minute * 60 + reading.second
        if minute != minuteKey {
            minuteKey = minute
            minuteHand.simdEulerAngles = Vec3(0, 0, -Float(reading.minuteAngle))
        }
        if options.showSeconds {
            // La trotteuse glisse : son angle suit la fraction de seconde (nulle quand l'heure est figée).
            let angle: Double = reading.secondAngle
            if angle != secondAngle {
                secondAngle = angle
                secondHand.simdEulerAngles = Vec3(0, 0, -Float(angle))
            }
        }
        let stamp: Int = reading.hour * 60 + reading.minute
        if stamp != textKey {
            textKey = stamp
            write(reading)
        }
    }

    /// La date et « AM »/« PM » : redessinés seulement quand le texte change.
    private func write(_ reading: ClockReading) {
        if let dateFace {
            let date: String = reading.dateText
            if date != dateShown {
                dateShown = date
                dateFace.diffuse.contents = AnalogClock.drawLabel(date, width: AnalogClock.dateSize.x, height: AnalogClock.dateSize.y,
                                                                  ink: UIColor(hex: 0x3A2A12), ground: UIColor(hex: AnalogClock.brassTone))
            }
        }
        if let suffixFace, let suffix = reading.suffix(options), suffix != suffixShown {
            suffixShown = suffix
            suffixFace.diffuse.contents = AnalogClock.drawLabel(suffix, width: AnalogClock.suffixSize.x, height: AnalogClock.suffixSize.y,
                                                                ink: UIColor(hex: 0xF4EFE2), ground: UIColor(hex: AnalogClock.inkTone))
        }
    }

    // MARK: Construire

    private static let brassTone: UInt32 = 0xC9A75E
    private static let inkTone: UInt32 = 0x1F2226
    /// La taille des étiquettes, dans l'unité de l'horloge : la plaque de la date, le guichet « AM »/« PM ».
    private static let dateSize = Vec2(0.192, 0.038)
    private static let suffixSize = Vec2(0.058, 0.028)

    /// Refait toute l'horloge d'après les options. Rare : seulement quand l'utilisateur touche à un réglage.
    private func rebuild() {
        node.childNodes.forEach { $0.removeFromParentNode() }
        hourKey = -1
        minuteKey = -1
        secondAngle = -1
        textKey = -1
        dateFace = nil
        suffixFace = nil
        dateShown = ""
        suffixShown = ""

        let lean: Float = AnalogClock.lean
        /// Le rayon et l'épaisseur du boîtier, le rayon du cadran.
        let radius: Float = 0.172
        let thick: Float = 0.07
        let dialR: Float = radius - 0.018
        /// La hauteur du cadran et des aiguilles sur l'axe du boîtier.
        let dialZ: Float = thick / 2 + 0.004
        let center = Vec3(0, 0.215, -0.03)

        let lacquer: SCNMaterial = Paint.gloss(UIColor(hex: 0x2B6B5F), shine: 0.6)
        let brass: SCNMaterial = Paint.gloss(UIColor(hex: AnalogClock.brassTone), shine: 0.8)
        let wood: SCNMaterial = Paint.matte(UIColor(hex: 0x6A4A33))
        let ink: SCNMaterial = Paint.gloss(UIColor(hex: AnalogClock.inkTone), shine: 0.4)

        // Le pied : un socle de bois et un col de laiton, sous le bas du boîtier (que l'inclinaison porte vers l'avant).
        let stand = SCNNode()
        stand.addChildNode(Build.box(Vec3(0.28, 0.028, 0.15), at: Vec3(0, 0.014, 0), material: wood, chamfer: 0.01))
        let neckZ: Float = center.z + radius * sin(lean) * 0.9
        stand.addChildNode(Build.cylinder(radius: 0.022, height: 0.06, at: Vec3(0, 0.05, neckZ), material: brass))
        // La plaque de la date, couchée sur l'avant du socle : son fond est fixe, son étiquette changera.
        let easel = SCNNode()
        easel.simdPosition = Vec3(0, 0.027, 0.064)
        easel.simdEulerAngles = Vec3(-0.75, 0, 0)
        if options.showDate {
            let plateW: Float = AnalogClock.dateSize.x + 0.012
            let plateH: Float = AnalogClock.dateSize.y + 0.01
            let backing = SCNNode()
            backing.simdPosition = easel.simdPosition
            backing.simdEulerAngles = easel.simdEulerAngles
            backing.addChildNode(Build.box(Vec3(plateW, plateH, 0.006), at: Vec3(0, plateH / 2, 0), material: brass, chamfer: 0.002))
            stand.addChildNode(backing)
            let label = AnalogClock.label(size: AnalogClock.dateSize, at: Vec3(0, plateH / 2, 0.0036),
                                          ground: UIColor(hex: AnalogClock.brassTone))
            easel.addChildNode(label.node)
            dateFace = label.face
            node.addChildNode(easel)
        }
        let foot = stand.flattenedClone()
        foot.castsShadow = true
        node.addChildNode(foot)

        // La tête : tout ce qui tourne avec le cadran. Dans son repère, le cadran regarde vers +z.
        let head = SCNNode()
        head.simdPosition = center
        head.simdEulerAngles = Vec3(-lean, 0, 0)
        node.addChildNode(head)

        // Ses pièces fixes, fondues en une seule forme : boîtier, cercle, repères, moyeu.
        let shell = SCNNode()
        let drum = Build.cylinder(radius: radius, height: thick, at: Vec3(0, 0, 0), material: lacquer)
        drum.simdEulerAngles = Vec3(Float.pi / 2, 0, 0)
        shell.addChildNode(drum)
        let ring = SCNTorus(ringRadius: CGFloat(radius - 0.006), pipeRadius: 0.012)
        ring.materials = [brass]
        let bezel = SCNNode(geometry: ring)
        bezel.simdPosition = Vec3(0, 0, thick / 2)
        bezel.simdEulerAngles = Vec3(Float.pi / 2, 0, 0)
        shell.addChildNode(bezel)
        // Les repères des heures, en relief : plus forts aux quarts.
        for i in 0..<12 {
            let quarter: Bool = i % 3 == 0
            let size: Vec3 = quarter ? Vec3(0.014, 0.04, 0.007) : Vec3(0.009, 0.028, 0.006)
            let a: Float = Float(i) / 12 * 2 * Float.pi
            let r: Float = dialR * 0.9 - size.y / 2
            let mark = Build.box(size, at: Vec3(sin(a) * r, cos(a) * r, dialZ + size.z / 2), material: ink, chamfer: 0.0015)
            mark.simdEulerAngles = Vec3(0, 0, -a)
            shell.addChildNode(mark)
        }
        let hub = Build.cylinder(radius: 0.012, height: 0.02, at: Vec3(0, 0, dialZ + 0.01), material: brass)
        hub.simdEulerAngles = Vec3(Float.pi / 2, 0, 0)
        shell.addChildNode(hub)
        let solid = shell.flattenedClone()
        solid.castsShadow = true
        head.addChildNode(solid)

        // Le cadran imprimé : chemin de fer des minutes et quatre chiffres.
        let dial = AnalogClock.disc(radius: dialR, image: AnalogClock.dialImage)
        dial.simdPosition = Vec3(0, 0, dialZ)
        dial.castsShadow = false
        head.addChildNode(dial)

        // Le guichet « AM »/« PM », sous l'axe.
        if !options.use24Hour {
            let label = AnalogClock.label(size: AnalogClock.suffixSize, at: Vec3(0, -dialR * 0.28, dialZ + 0.0012),
                                          ground: UIColor(hex: AnalogClock.inkTone))
            head.addChildNode(label.node)
            suffixFace = label.face
        }

        // Les aiguilles : chacune tourne autour de l'axe, à sa hauteur au-dessus du cadran.
        hourHand = SCNNode()
        hourHand.simdPosition = Vec3(0, 0, dialZ)
        hourHand.addChildNode(AnalogClock.blade(Vec3(0.017, 0.088, 0.005), at: Vec3(0, 0.03, 0.007), material: ink))
        head.addChildNode(hourHand)
        minuteHand = SCNNode()
        minuteHand.simdPosition = Vec3(0, 0, dialZ)
        minuteHand.addChildNode(AnalogClock.blade(Vec3(0.011, 0.135, 0.004), at: Vec3(0, 0.05, 0.013), material: ink))
        head.addChildNode(minuteHand)
        secondHand = SCNNode()
        if options.showSeconds {
            let red: SCNMaterial = Paint.gloss(UIColor(hex: 0xD8432E), shine: 0.5)
            secondHand.simdPosition = Vec3(0, 0, dialZ)
            secondHand.addChildNode(AnalogClock.blade(Vec3(0.004, 0.165, 0.003), at: Vec3(0, 0.045, 0.018), material: red))
            let weight = Build.cylinder(radius: 0.009, height: 0.003, at: Vec3(0, -0.028, 0.018), material: red)
            weight.simdEulerAngles = Vec3(Float.pi / 2, 0, 0)
            weight.castsShadow = false
            secondHand.addChildNode(weight)
            head.addChildNode(secondHand)
        }

        // Le verre : une calotte à peine bombée, qui accroche un reflet quand la tête bouge.
        let glass = Build.sphere(radius: dialR + 0.003, at: Vec3(0, 0, dialZ), material: Paint.glass(opacity: 0.14))
        glass.simdScale = Vec3(1, 1, 0.26)
        glass.castsShadow = false
        head.addChildNode(glass)

        // L'heure du moment.
        point(ClockSource.now())
    }

    /// Une aiguille : une lame fine, sans ombre (le cadran est trop près pour qu'elle se voie).
    private static func blade(_ size: Vec3, at center: Vec3, material: SCNMaterial) -> SCNNode {
        let blade = Build.box(size, at: center, material: material, chamfer: min(size.x, size.z) * 0.3)
        blade.castsShadow = false
        return blade
    }

    /// Une étiquette plate, face vers +z, centrée en `center` : le pan et sa matière, dont on changera l'image.
    private static func label(size: Vec2, at center: Vec3, ground: UIColor) -> (node: SCNNode, face: SCNMaterial) {
        let w: Float = size.x / 2
        let h: Float = size.y / 2
        let corners: [Vec3] = [Vec3(center.x - w, center.y - h, center.z), Vec3(center.x + w, center.y - h, center.z),
                               Vec3(center.x + w, center.y + h, center.z), Vec3(center.x - w, center.y + h, center.z)]
        let empty: UIImage = AnalogClock.drawLabel("", width: size.x, height: size.y, ink: ground, ground: ground)
        let panel = Build.panel(corners, material: Paint.image(empty))
        panel.castsShadow = false
        if let face = panel.geometry?.firstMaterial { return (panel, face) }
        let spare = SCNMaterial()
        panel.geometry?.firstMaterial = spare
        return (panel, spare)
    }

    /// Un disque plat, face vers +z, qui porte une image carrée (le cercle inscrit dans l'image).
    private static func disc(radius: Float, image: UIImage) -> SCNNode {
        let steps: Int = 48
        var positions: [SCNVector3] = [SCNVector3(x: 0, y: 0, z: 0)]
        var normals: [SCNVector3] = [SCNVector3(x: 0, y: 0, z: 1)]
        var coordinates: [CGPoint] = [CGPoint(x: 0.5, y: 0.5)]
        var indices: [UInt16] = []
        for i in 0..<steps {
            let a: Float = Float(i) / Float(steps) * 2 * Float.pi
            let x: Float = cos(a)
            let y: Float = sin(a)
            positions.append(SCNVector3(x: x * radius, y: y * radius, z: 0))
            normals.append(SCNVector3(x: 0, y: 0, z: 1))
            // L'image a son origine en haut à gauche : y vers le bas.
            coordinates.append(CGPoint(x: CGFloat(0.5 + x * 0.5), y: CGFloat(0.5 - y * 0.5)))
            let next: Int = (i + 1) % steps
            indices.append(0)
            indices.append(UInt16(i + 1))
            indices.append(UInt16(next + 1))
        }
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: positions), SCNGeometrySource(normals: normals),
                                             SCNGeometrySource(textureCoordinates: coordinates)],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        geometry.materials = [Paint.image(image)]
        return SCNNode(geometry: geometry)
    }

    // MARK: Les images

    /// Le cadran, dessiné une fois.
    private static let dialImage: UIImage = AnalogClock.drawDial()

    private static func drawDial() -> UIImage {
        Paint.draw(width: 512, height: 512) { c, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius: CGFloat = size.width / 2
            let ink: UIColor = UIColor(hex: AnalogClock.inkTone)
            c.setFillColor(UIColor(hex: 0xF4EFE2).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            // Le bord s'assombrit à peine : le cadran paraît légèrement creusé.
            let colors: [CGColor] = [UIColor(red: 0.4, green: 0.3, blue: 0.15, alpha: 0).cgColor,
                                     UIColor(red: 0.4, green: 0.3, blue: 0.15, alpha: 0.2).cgColor]
            let stops: [CGFloat] = [0.55, 1]
            if let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: stops) {
                c.drawRadialGradient(shade, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
            }

            // Le chemin de fer : soixante traits, plus longs toutes les cinq minutes.
            c.setStrokeColor(ink.cgColor)
            for i in 0..<60 {
                let a: CGFloat = CGFloat(i) / 60 * 2 * CGFloat.pi
                let long: Bool = i % 5 == 0
                let r0: CGFloat = radius * (long ? 0.925 : 0.95)
                let r1: CGFloat = radius * 0.985
                c.setLineWidth(long ? 5 : 2.5)
                c.move(to: CGPoint(x: center.x + sin(a) * r0, y: center.y - cos(a) * r0))
                c.addLine(to: CGPoint(x: center.x + sin(a) * r1, y: center.y - cos(a) * r1))
                c.strokePath()
            }

            // Quatre chiffres, en dedans des repères en relief.
            let font: UIFont = UIFont.systemFont(ofSize: radius * 0.215, weight: .semibold)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
            let numerals: [String] = ["12", "3", "6", "9"]
            for (i, numeral) in numerals.enumerated() {
                let a: CGFloat = CGFloat(i) / 4 * 2 * CGFloat.pi
                let r: CGFloat = radius * 0.52
                let middle = CGPoint(x: center.x + sin(a) * r, y: center.y - cos(a) * r)
                let text: NSString = numeral as NSString
                let w: CGFloat = text.size(withAttributes: attributes).width
                let baseline: CGFloat = middle.y + font.capHeight / 2
                text.draw(at: CGPoint(x: middle.x - w / 2, y: baseline - font.ascender), withAttributes: attributes)
            }
        }
    }

    /// Une étiquette : un texte centré sur un fond uni. `width`, `height` : sa taille dans l'unité de l'horloge.
    private static func drawLabel(_ string: String, width: Float, height: Float, ink: UIColor, ground: UIColor) -> UIImage {
        let wide: Int = max(8, Int((width * density).rounded()))
        let high: Int = max(8, Int((height * density).rounded()))
        return Paint.draw(width: wide, height: high) { c, size in
            c.setFillColor(ground.cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            guard !string.isEmpty else { return }
            let text: NSString = string as NSString
            var font: UIFont = UIFont.systemFont(ofSize: size.height * 0.62, weight: .semibold)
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
