import Projection
import SceneKit
import UIKit
import simd

/// Le pense-bête : un carré de papier jaune collé au mur, avec le prochain rendez-vous écrit à la main.
///
/// Objet de mur (voir `RoomAnchors.transform`) : le dos à l'origine, y vers le haut, z qui sort du mur ; centré sur
/// l'origine, 0,22 de côté (l'unité vaut le petit côté de la pièce). Le haut est collé, le bas se décolle un peu et un
/// coin rebique : la feuille est une vraie surface courbe, qui prend la lumière et fait une ombre sur le mur.
///
/// Le dessin n'est refait que si le texte change (un autre rendez-vous, ou « demain » qui devient une heure).
final class CalendarNote: Placeable {
    let node = SCNNode()
    let slot: Slot = .note
    var placement: Placement?

    /// Le prochain rendez-vous. `nil` : « Rien de prévu ».
    var event: (title: String, start: Date)? { didSet { dirty = true } }
    /// Il dure toute la journée : on n'écrit pas d'heure.
    var allDay: Bool = false { didSet { dirty = true } }

    static let side: Float = 0.22

    private let paper: SCNMaterial
    private var dirty = true
    /// Ce qui est écrit en ce moment.
    private var written: String?
    private var checked: TimeInterval = 0

    init() {
        let sheet = SCNMaterial()
        sheet.lightingModel = .lambert
        sheet.diffuse.contents = UIColor(hex: 0xFBE36F)
        sheet.diffuse.mipFilter = .linear
        sheet.isDoubleSided = true
        paper = sheet
        node.addChildNode(CalendarNote.makeSheet(material: sheet))

        // Le bout de ruban adhésif, à cheval sur le haut de la feuille et sur le mur, un peu de travers.
        let film = Paint.matte(UIColor(hex: 0xF3ECD2))
        film.transparency = 0.72
        let w: Float = 0.085, h: Float = 0.028
        let tape = Build.panel([Vec3(-w / 2, -h / 2, 0), Vec3(w / 2, -h / 2, 0), Vec3(w / 2, h / 2, 0), Vec3(-w / 2, h / 2, 0)], material: film)
        tape.simdPosition = Vec3(0.012, CalendarNote.side / 2 - 0.004, 0.0034)
        tape.simdEulerAngles = Vec3(0, 0, -0.09)
        tape.castsShadow = false
        node.addChildNode(tape)
    }

    /// La feuille : collée en haut, de plus en plus décollée vers le bas, le coin de droite davantage.
    private static func makeSheet(material: SCNMaterial) -> SCNNode {
        let columns = 6, rows = 8
        let size: Float = side
        let lift: Float = 0.016, corner: Float = 0.016
        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var coordinates: [CGPoint] = []
        var indices: [UInt16] = []
        for row in 0...rows {
            // De 0 (le bord collé, en haut) à 1 (le bord libre, en bas)
            let down: Float = Float(row) / Float(rows)
            for column in 0...columns {
                let across: Float = Float(column) / Float(columns)
                let x: Float = (across - 0.5) * size
                let y: Float = (0.5 - down) * size
                let bend: Float = lift + corner * across * across
                let z: Float = 0.002 + bend * down * down
                positions.append(SCNVector3(x, y, z))
                // La pente de la feuille, pour qu'elle prenne la lumière comme une surface courbe.
                let slopeY: Float = -2 * bend * down / size
                let slopeX: Float = 2 * corner * across * down * down / size
                let normal: Vec3 = simd_normalize(Vec3(-slopeX, -slopeY, 1))
                normals.append(SCNVector3(normal.x, normal.y, normal.z))
                coordinates.append(CGPoint(x: CGFloat(across), y: CGFloat(down)))
            }
        }
        let stride: Int = columns + 1
        for row in 0..<rows {
            for column in 0..<columns {
                let a = UInt16(row * stride + column)
                let b = UInt16((row + 1) * stride + column)
                indices.append(contentsOf: [a, b, a + 1, a + 1, b, b + 1])
            }
        }
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: positions), SCNGeometrySource(normals: normals),
                                             SCNGeometrySource(textureCoordinates: coordinates)],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        geometry.materials = [material]
        return SCNNode(geometry: geometry)
    }

    func layout(_ anchors: RoomAnchors) {
        settle(anchors)
    }

    func update(_ frame: RoomFrame) {
        // Le texte dépend aussi de l'heure (« demain 9:00 » devient « 9:00 » à minuit) : on le revoit de temps en temps.
        guard dirty || frame.time - checked > 20 else { return }
        dirty = false
        checked = frame.time
        let lines = CalendarNote.lines(event: event, allDay: allDay, now: ClockSource.frozen ?? Date())
        let text: String = lines.when + "\n" + lines.title
        guard text != written else { return }
        written = text
        paper.diffuse.contents = CalendarNote.draw(when: lines.when, title: lines.title)
    }

    // MARK: Le texte

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: Lang.french ? "fr_FR" : "en_US")
        formatter.dateFormat = Lang.french ? "H:mm" : "h:mm a"
        return formatter
    }()

    private static let weekday: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: Lang.french ? "fr_FR" : "en_US")
        formatter.dateFormat = "EEE"
        return formatter
    }()

    /// Ce qu'on écrit : le moment (« 14:30 », « demain 9:00 », « jeu. 9:00 ») et le titre. Sans rendez-vous, pas de
    /// moment et « Rien de prévu ».
    static func lines(event: (title: String, start: Date)?, allDay: Bool, now: Date) -> (when: String, title: String) {
        guard let event else { return (when: "", title: T("Rien de prévu", "Nothing planned")) }
        let calendar = Calendar.current
        let today: Date = calendar.startOfDay(for: now)
        let thatDay: Date = calendar.startOfDay(for: event.start)
        let days: Int = calendar.dateComponents([.day], from: today, to: thatDay).day ?? 0
        var day: String = ""
        if days == 1 {
            day = T("demain", "tomorrow")
        } else if days > 1 {
            day = weekday.string(from: event.start)
        }
        var when: String
        if allDay {
            when = days <= 0 ? T("aujourd'hui", "today") : day
        } else {
            let time: String = clock.string(from: event.start)
            when = day.isEmpty ? time : day + " " + time
        }
        if when.isEmpty { when = T("aujourd'hui", "today") }
        return (when: when, title: event.title)
    }

    // MARK: Le dessin

    private static func draw(when: String, title: String) -> UIImage {
        Paint.draw(width: 384, height: 384) { c, size in
            // Le papier : jaune, un peu plus sombre vers le bas, avec la bande de colle en haut.
            LivingKit.fade(c, in: CGRect(origin: .zero, size: size), top: UIColor(hex: 0xFDE877), bottom: UIColor(hex: 0xF3D455))
            c.setFillColor(UIColor(white: 0, alpha: 0.05).cgColor)
            c.fill(CGRect(x: 0, y: 0, width: size.width, height: 46))

            let margin: CGFloat = 30
            let room: CGFloat = size.width - margin * 2
            let ink = UIColor(hex: 0x24304F)
            if when.isEmpty {
                // Rien de prévu : juste ces mots, et un trait ondulé dessous.
                let line: NSAttributedString = LivingKit.line(title, font: "Noteworthy-Bold", size: 60, color: ink.withAlphaComponent(0.8), width: room)
                let box: CGSize = line.size()
                let top: CGFloat = (size.height - box.height) / 2 - 6
                line.draw(at: CGPoint(x: (size.width - box.width) / 2, y: top))
                wave(c, from: CGPoint(x: (size.width - box.width) / 2, y: top + box.height + 6), length: box.width,
                     color: UIColor(hex: 0xC2553A))
                return
            }

            // Le moment, au feutre, souligné d'un trait ondulé.
            let head: NSAttributedString = LivingKit.line(when, font: "MarkerFelt-Wide", size: 92, color: UIColor(hex: 0xC2412D), width: room)
            let headBox: CGSize = head.size()
            let headTop: CGFloat = 54
            head.draw(at: CGPoint(x: margin, y: headTop))
            let under: CGFloat = headTop + headBox.height + 2
            wave(c, from: CGPoint(x: margin, y: under), length: min(room, headBox.width + 10), color: UIColor(hex: 0xC2412D))

            // Le titre, au stylo, sur deux lignes au plus.
            let font: UIFont = UIFont(name: "Noteworthy-Bold", size: 52) ?? UIFont.systemFont(ofSize: 50, weight: .semibold)
            let style = NSMutableParagraphStyle()
            style.lineBreakMode = .byWordWrapping
            style.maximumLineHeight = 62
            style.minimumLineHeight = 62
            let body = NSAttributedString(string: title, attributes: [.font: font, .foregroundColor: ink, .paragraphStyle: style])
            let bodyTop: CGFloat = under + 16
            let bodyHeight: CGFloat = min(62 * 2 + 6, size.height - bodyTop - 14)
            body.draw(with: CGRect(x: margin, y: bodyTop, width: room, height: bodyHeight),
                      options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
        }
    }

    /// Un trait ondulé, comme tracé d'un geste.
    private static func wave(_ c: CGContext, from start: CGPoint, length: CGFloat, color: UIColor) {
        guard length > 4 else { return }
        c.setStrokeColor(color.cgColor)
        c.setLineWidth(5)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        c.move(to: start)
        let steps: Int = max(2, Int(length / 26))
        let step: CGFloat = length / CGFloat(steps)
        for i in 0..<steps {
            let x: CGFloat = start.x + CGFloat(i) * step
            let dip: CGFloat = i % 2 == 0 ? 5 : -4
            let end = CGPoint(x: x + step, y: start.y)
            let control = CGPoint(x: x + step / 2, y: start.y + dip)
            c.addQuadCurve(to: end, control: control)
        }
        c.strokePath()
    }
}
