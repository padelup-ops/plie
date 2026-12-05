import Projection
import SceneKit
import UIKit
import simd

/// Les chiffres en volume : de gros chiffres laqués, chacun de sa couleur, posés à même le sol comme des jouets. Ils
/// penchent en arrière pour se lire d'en haut et sont un peu de travers les uns par rapport aux autres. Entre les
/// heures et les minutes, deux perles sur une tige ; les secondes et « AM »/« PM » sont de petits blocs au bout du
/// rang ; la date, de petites lettres couchées devant.
///
/// Fabriquer une forme de texte coûte cher : chaque chiffre de chaque couleur n'est construit qu'une fois, la
/// première fois qu'on en a besoin, puis gardé. Un chiffre qui change emprunte la forme déjà faite et fait un petit
/// saut.
final class BlockClock: ClockFace {
    let node = SCNNode()
    var placement: Placement?
    var options = ClockOptions() {
        didSet { if oldValue != options { rebuild() } }
    }

    /// Une forme de texte et sa boîte englobante, dans les unités de la police.
    private struct Glyph {
        let geometry: SCNGeometry
        let low: Vec3
        let high: Vec3
    }

    /// Un chiffre du rang : le nœud qui le pose (place, travers, inclinaison) et celui qui porte sa forme.
    private final class Block {
        let holder = SCNNode()
        let shape = SCNNode()
        /// Sa couleur (un rang de `tones`), la hauteur de ses capitales et son épaisseur (en part de cette hauteur).
        let tint: Int
        let height: Float
        let deep: Float
        var home = Vec3(0, 0, 0)
        var shown: String = ""
        /// Le début du saut en cours (`RoomFrame.time`). `nil` : le chiffre est posé.
        var hop: TimeInterval?

        init(tint: Int, height: Float, deep: Float) {
            self.tint = tint
            self.height = height
            self.deep = deep
            holder.addChildNode(shape)
        }
    }

    // MARK: Les formes

    /// Les couleurs : heures, minutes, secondes (deux chacune), puis le texte de la date et de « AM »/« PM ».
    private static let tones: [UInt32] = [0xEF5A4C, 0xF5A623, 0x1E9E95, 0x4257D6, 0x8E5BD9, 0x58B368, 0x2B3350]
    private static let lacquers: [SCNMaterial] = BlockClock.tones.map { Paint.gloss(UIColor(hex: $0), shine: 0.75) }
    private static let textTint: Int = 6

    /// La police : la plus grasse, arrondie si l'appareil la propose.
    private static let font: UIFont = {
        let plain: UIFont = UIFont.systemFont(ofSize: 10, weight: .heavy)
        if let rounded = plain.fontDescriptor.withDesign(.rounded) { return UIFont(descriptor: rounded, size: 10) }
        return plain
    }()
    private static let capHeight: Float = Float(max(0.001, BlockClock.font.capHeight))
    /// Les chiffres sont un peu resserrés : plus hauts pour la même largeur.
    private static let squeeze: Float = 0.74
    /// La place que prend un chiffre dans le rang, en part de la hauteur des capitales : celle du plus large.
    private static let slotRatio: Float = {
        var widest: CGFloat = 0
        for digit in "0123456789" {
            let text: NSString = String(digit) as NSString
            let attributes: [NSAttributedString.Key: Any] = [.font: BlockClock.font]
            widest = max(widest, text.size(withAttributes: attributes).width)
        }
        return Float(widest) / BlockClock.capHeight * BlockClock.squeeze
    }()

    private static var cache: [String: Glyph] = [:]
    private static let cacheLock = NSLock()

    /// La forme de ce texte dans cette couleur, prise dans la réserve ou construite si c'est la première fois.
    /// La réserve sert à tous les `BlockClock`, sur le fil principal comme sur celui du rendu : d'où le verrou.
    private static func glyph(_ string: String, tint: Int, deep: Float) -> Glyph {
        let key: String = "\(string)|\(tint)|\(deep)"
        cacheLock.lock()
        let found: Glyph? = cache[key]
        cacheLock.unlock()
        if let found { return found }
        let made: Glyph = make(string, tint: tint, deep: deep)
        cacheLock.lock()
        cache[key] = made
        cacheLock.unlock()
        return made
    }

    /// Construit une forme de texte aux arêtes adoucies. `deep` : l'épaisseur, en part de la hauteur des capitales.
    private static func make(_ string: String, tint: Int, deep: Float) -> Glyph {
        let depth: Float = deep * capHeight
        let text = SCNText(string: string, extrusionDepth: CGFloat(depth))
        text.font = font
        text.flatness = 0.04
        text.chamferRadius = CGFloat(min(0.3, depth * 0.2))
        text.materials = [lacquers[max(0, min(lacquers.count - 1, tint))]]
        let box = text.boundingBox
        return Glyph(geometry: text, low: Vec3(box.min.x, box.min.y, box.min.z), high: Vec3(box.max.x, box.max.y, box.max.z))
    }

    /// Met une forme dans son nœud : centrée de gauche à droite, le bas sur le sol, la face avant à z = 0. Le nœud
    /// parent penche donc autour de l'arête avant du bas : l'arrière du pied passe sous le sol, où on ne le voit pas,
    /// et le chiffre paraît taillé en biseau, bien assis. Rend sa largeur.
    @discardableResult
    private static func fit(_ glyph: Glyph, into shape: SCNNode, height: Float) -> Float {
        let s: Float = height / capHeight
        let middle: Float = (glyph.low.x + glyph.high.x) / 2
        shape.geometry = glyph.geometry
        shape.simdScale = Vec3(s * squeeze, s, s)
        shape.simdPosition = Vec3(-middle * s * squeeze, -glyph.low.y * s, -glyph.high.z * s)
        shape.castsShadow = true
        return (glyph.high.x - glyph.low.x) * s * squeeze
    }

    /// Comment se tient un objet posé : tourné de `yaw` sur lui-même, puis penché de `lean` vers l'arrière.
    private static func stance(yaw: Float, lean: Float) -> simd_quatf {
        simd_quatf(angle: yaw, axis: Vec3(0, 1, 0)) * simd_quatf(angle: -lean, axis: Vec3(1, 0, 0))
    }

    // MARK: L'état

    /// Le travers de chaque chiffre, son inclinaison et son écart d'avant en arrière : toujours les mêmes.
    private static let yaws: [Float] = [0.09, -0.06, 0.05, -0.1, 0.12, -0.07]
    private static let leans: [Float] = [0.2, 0.24, 0.19, 0.23, 0.28, 0.25]
    private static let nudges: [Float] = [0, -0.012, 0.006, -0.008, 0.01, 0]
    /// La durée et la hauteur du saut d'un chiffre qui change.
    private static let hopTime: Double = 0.32
    private static let hopHeight: Float = 0.03

    private let row = SCNNode()
    private var blocks: [Block] = []
    /// Ce pour quoi le rang a été disposé : le nombre de chiffres des heures et « AM »/« PM ». Vide : à refaire.
    private var built: String = ""
    /// L'heure affichée, en secondes depuis minuit. −1 : rien encore.
    private var stamp: Int = -1
    /// Combien de chiffres sont en train de sauter.
    private var hopping: Int = 0
    private var dateHolder: SCNNode?
    private var dateShown: String = ""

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
            // Une heure figée (captures) s'affiche sans saut : l'image est stable.
            let time: TimeInterval? = ClockSource.frozen == nil ? frame.time : nil
            show(reading, hopAt: time)
        }
        if hopping > 0 { animate(frame.time) }
    }

    // MARK: Construire

    /// Repart de zéro d'après les options. Rare : seulement quand l'utilisateur touche à un réglage.
    private func rebuild() {
        node.childNodes.forEach { $0.removeFromParentNode() }
        node.addChildNode(row)
        built = ""
        stamp = -1
        dateHolder = nil
        dateShown = ""
        show(ClockSource.now(), hopAt: nil)
    }

    /// Dispose le rang : les chiffres des heures, les deux perles, les minutes, puis les secondes et « AM »/« PM » en
    /// petit. Le tout est ramené à la largeur prévue pour l'horloge et centré.
    private func arrange(hourDigits: Int, suffix: String) {
        row.childNodes.forEach { $0.removeFromParentNode() }
        blocks = []
        hopping = 0

        let big: Float = 0.235
        let small: Float = big * 0.42
        let slot: Float = big * BlockClock.slotRatio + 0.008
        let smallSlot: Float = small * BlockClock.slotRatio + 0.004
        var x: Float = 0

        /// Ajoute un chiffre au bout du rang.
        func add(tint: Int, height: Float, deep: Float, width: Float) {
            let block = Block(tint: tint, height: height, deep: deep)
            let i: Int = blocks.count % BlockClock.yaws.count
            block.home = Vec3(x + width / 2, 0, BlockClock.nudges[i])
            block.holder.simdPosition = block.home
            block.holder.simdOrientation = BlockClock.stance(yaw: BlockClock.yaws[i], lean: BlockClock.leans[i])
            row.addChildNode(block.holder)
            blocks.append(block)
            x += width
        }

        // Les heures : un chiffre ou deux (« 9 » sur 12 heures).
        for i in 0..<hourDigits {
            add(tint: i, height: big, deep: 0.3, width: slot)
        }

        // Les deux-points : deux perles enfilées sur une tige, penchées comme les chiffres.
        let colonW: Float = 0.05
        let ivory: SCNMaterial = Paint.gloss(UIColor(hex: 0xF3EEE4), shine: 0.7)
        let colon = SCNNode()
        colon.simdPosition = Vec3(x + colonW / 2, 0, -0.022)
        colon.simdOrientation = BlockClock.stance(yaw: 0, lean: 0.22)
        colon.addChildNode(Build.cylinder(radius: 0.005, height: big * 0.8, at: Vec3(0, big * 0.4, 0),
                                          material: Paint.gloss(UIColor(hex: 0xB4B8BF), shine: 0.8)))
        colon.addChildNode(Build.sphere(radius: 0.021, at: Vec3(0, big * 0.3, 0), material: ivory))
        colon.addChildNode(Build.sphere(radius: 0.021, at: Vec3(0, big * 0.68, 0), material: ivory))
        row.addChildNode(colon)
        x += colonW

        // Les minutes
        add(tint: 2, height: big, deep: 0.3, width: slot)
        add(tint: 3, height: big, deep: 0.3, width: slot)

        // Les secondes, en petit
        if options.showSeconds {
            x += 0.02
            add(tint: 4, height: small, deep: 0.45, width: smallSlot)
            add(tint: 5, height: small, deep: 0.45, width: smallSlot)
        }

        // « AM » ou « PM », en petit au bout du rang : un seul bloc, qui ne change qu'avec la disposition.
        if !suffix.isEmpty {
            x += 0.02
            let holder = SCNNode()
            let shape = SCNNode()
            holder.addChildNode(shape)
            let height: Float = big * 0.3
            let glyph: Glyph = BlockClock.glyph(suffix, tint: BlockClock.textTint, deep: 0.5)
            let width: Float = BlockClock.fit(glyph, into: shape, height: height)
            holder.simdPosition = Vec3(x + width / 2, 0, 0.008)
            holder.simdOrientation = BlockClock.stance(yaw: -0.08, lean: 0.3)
            row.addChildNode(holder)
            x += width
        }

        // Le rang tient dans la largeur prévue et se centre. Avec la date devant, il recule un peu.
        let scale: Float = min(1, 0.68 / max(0.01, x))
        row.simdScale = Vec3(repeating: scale)
        row.simdPosition = Vec3(-x / 2 * scale, 0, options.showDate ? -0.02 : 0.02)
    }

    // MARK: Afficher

    /// Met les chiffres et la date à l'heure. `time` : l'instant où commencent les sauts ; `nil` : sans saut.
    private func show(_ reading: ClockReading, hopAt time: TimeInterval?) {
        let hours: String = reading.hourText(options)
        let suffix: String = reading.suffix(options) ?? ""
        // Sur 12 heures, le rang change de forme entre « 9 » et « 10 », et entre « AM » et « PM ».
        let wanted: String = "\(hours.count)|\(suffix)"
        let fresh: Bool = wanted != built
        if fresh {
            built = wanted
            arrange(hourDigits: hours.count, suffix: suffix)
        }
        var text: String = hours + reading.minuteText
        if options.showSeconds { text += reading.secondText }
        var index: Int = 0
        for symbol in text {
            if index < blocks.count { put(String(symbol), in: blocks[index], hopAt: fresh ? nil : time) }
            index += 1
        }

        let date: String = options.showDate ? reading.dateText.uppercased() : ""
        if date != dateShown {
            dateShown = date
            write(date)
        }
    }

    /// Change le chiffre d'un bloc : la forme vient de la réserve, rien n'est construit si elle y est déjà.
    private func put(_ text: String, in block: Block, hopAt time: TimeInterval?) {
        guard text != block.shown else { return }
        block.shown = text
        BlockClock.fit(BlockClock.glyph(text, tint: block.tint, deep: block.deep), into: block.shape, height: block.height)
        guard let time else { return }
        if block.hop == nil { hopping += 1 }
        block.hop = time
    }

    /// Fait sauter les chiffres qui viennent de changer : une petite cloche, puis ils se reposent.
    private func animate(_ time: TimeInterval) {
        for block in blocks {
            guard let start = block.hop else { continue }
            let t: Float = Float((time - start) / BlockClock.hopTime)
            if t >= 1 {
                block.holder.simdPosition = block.home
                block.hop = nil
                hopping -= 1
            } else {
                let p: Float = max(0, t)
                let up: Float = BlockClock.hopHeight * 4 * p * (1 - p)
                block.holder.simdPosition = block.home + Vec3(0, up, 0)
            }
        }
    }

    /// La date : de petites capitales couchées devant le rang. Refaite seulement quand le texte change (une fois par
    /// jour) : elle ne passe pas par la réserve, qui grossirait d'une forme par jour.
    private func write(_ date: String) {
        dateHolder?.removeFromParentNode()
        dateHolder = nil
        guard !date.isEmpty else { return }
        let holder = SCNNode()
        let shape = SCNNode()
        holder.addChildNode(shape)
        let glyph: Glyph = BlockClock.make(date, tint: BlockClock.textTint, deep: 0.5)
        let width: Float = BlockClock.fit(glyph, into: shape, height: 0.036)
        holder.simdPosition = Vec3(0, 0, 0.1)
        holder.simdOrientation = BlockClock.stance(yaw: 0.03, lean: 0.5)
        holder.simdScale = Vec3(repeating: min(1, 0.62 / max(0.01, width)))
        node.addChildNode(holder)
        dateHolder = holder
    }
}
