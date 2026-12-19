import QuartzCore
import SceneKit
import SwiftUI
import UIKit
import simd

// MARK: - La pochette surprise
//
// Une pochette de cartes posée sur le pli. On la fait tourner du doigt comme les autres objets ; un bouton la
// déchire : le haut s'arrache et s'envole, une carte brillante en sort, la pochette tombe. La carte a deux faces et
// un reflet qui glisse quand on la tourne ou qu'on bouge la tête. Un autre bouton apporte une nouvelle pochette.
//
// Les cartes sont celles des objets de Fold Holo (la Terre, le T-Rex, la fusée…), tirées au sort selon leur rareté.
// L'app retient celles qui ont déjà été trouvées, sur l'appareil seulement. Il n'y a rien à acheter ni à gagner :
// c'est une collection pour le plaisir. Tous les dessins (pochette, cartes, dos) sont faits par l'app.

/// Une carte à collectionner : un objet de Fold Holo, sa rareté, sa couleur.
struct HoloCard: Equatable, Identifiable {
    enum Rarity: Int, CaseIterable {
        case common, rare, legendary

        var name: String {
            switch self {
            case .common: return T("Commune", "Common")
            case .rare: return T("Rare", "Rare")
            case .legendary: return T("Légendaire", "Legendary")
            }
        }

        /// La part des pochettes qui donnent une carte de cette rareté.
        var share: Float {
            switch self {
            case .common: return 0.6
            case .rare: return 0.3
            case .legendary: return 0.1
            }
        }
    }

    let id: String
    let symbol: String
    let name: String
    let rarity: Rarity
    let tint: UInt32
    /// Son numéro dans la collection, à partir de 1.
    let number: Int
}

enum Cards {
    static let legendary: Set<String> = ["trex", "diplodocus", "holo", Monuments.id]
    static let rare: Set<String> = ["planet", "jupiter", "rocket", "crystal", Robot.id, Mirror.id, SpaceRun.id, Tunnel.id]
    private static let tints: [String: UInt32] = [
        "earth": 0x2E86FF, "moon": 0xB8C4D6, "planet": 0xE8B96A, "jupiter": 0xD98A4E, "mars": 0xE2553A,
        "trex": 0x57C44F, "diplodocus": 0x3FB8A0, "rocket": 0xFF6B3D, "lighthouse": 0xFFC83D, "gyro": 0xC9A227,
        "crystal": 0xA66BFF, "bonsai": 0x4FB06A, "holo": 0x58C8FF,
    ]
    private static let palette: [UInt32] = [0xFF4FA3, 0x7A5CFF, 0x39D5FF, 0xFFB54A, 0x4DFFB4, 0xFF7A59]

    /// Toute la collection : une carte par objet de la galerie, sauf la pochette elle-même et le cube de test.
    static var all: [HoloCard] {
        let shown = Gallery.all.filter { $0.id != CardPack.id && $0.id != TestCube.id }
        return shown.enumerated().map { index, item in
            let rarity: HoloCard.Rarity = legendary.contains(item.id) ? .legendary : (rare.contains(item.id) ? .rare : .common)
            return HoloCard(id: item.id, symbol: item.symbol, name: item.name, rarity: rarity,
                            tint: tints[item.id] ?? palette[index % palette.count], number: index + 1)
        }
    }

    /// Tire une carte : `rarityRoll` (de 0 à 1) choisit la rareté selon les parts, `cardRoll` la carte dans cette
    /// rareté. Si aucune carte n'a cette rareté, toutes sont en jeu. Rien si la liste est vide.
    static func pick(rarityRoll: Float, cardRoll: Float, among cards: [HoloCard]) -> HoloCard? {
        guard !cards.isEmpty else { return nil }
        let roll = rarityRoll.isFinite ? max(0, min(0.9999, rarityRoll)) : 0
        var rarity = HoloCard.Rarity.legendary
        var edge: Float = 0
        for candidate in HoloCard.Rarity.allCases {
            edge += candidate.share
            if roll < edge {
                rarity = candidate
                break
            }
        }
        let same = cards.filter { $0.rarity == rarity }
        let pool = same.isEmpty ? cards : same
        let at = cardRoll.isFinite ? max(0, min(0.9999, cardRoll)) : 0
        return pool[min(pool.count - 1, Int(at * Float(pool.count)))]
    }
}

/// Les cartes déjà trouvées, gardées sur l'appareil.
final class CardAlbum {
    static let key = "holofold.cards"
    private let store: UserDefaults
    private let lock = NSLock()
    private var found: Set<String>

    init(store: UserDefaults = .standard) {
        self.store = store
        found = Set(store.stringArray(forKey: CardAlbum.key) ?? [])
    }

    /// Combien de cartes de `cards` ont été trouvées.
    func count(among cards: [HoloCard]) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return cards.filter { found.contains($0.id) }.count
    }

    func has(_ id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return found.contains(id)
    }

    /// Range une carte. Vrai si elle est nouvelle.
    @discardableResult
    func add(_ id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard found.insert(id).inserted else { return false }
        store.set(found.sorted(), forKey: CardAlbum.key)
        return true
    }
}

/// Où en est la pochette, pour l'interface.
enum PackStatus: Equatable {
    /// Fermée : on peut la déchirer.
    case sealed
    /// En train de s'ouvrir.
    case opening
    /// Ouverte : la carte, si elle est nouvelle, et où en est la collection.
    case open(card: HoloCard, new: Bool, found: Int, total: Int)
}

/// L'état de la pochette, partagé entre l'interface (qui la déchire) et la scène (qui la montre).
final class PackTable {
    /// Ce que la scène doit montrer à un instant donné.
    struct Frame: Equatable {
        /// Le numéro de la pochette : il change à chaque nouvelle pochette.
        var serial: Int
        var card: HoloCard
        /// Depuis combien de secondes elle est déchirée. Rien : elle est fermée.
        var torn: Float?
        /// Depuis combien de secondes elle est arrivée.
        var entered: Float
    }

    let album: CardAlbum
    private let lock = NSLock()
    private var serial = 0
    private var card: HoloCard
    private var rippedAt: TimeInterval?
    private var bornAt: TimeInterval = -1000
    private var pinned: Float?
    private var fresh = false

    init(album: CardAlbum = CardAlbum(), first: HoloCard? = nil) {
        self.album = album
        let cards = Cards.all
        card = first ?? Cards.pick(rarityRoll: .random(in: 0..<1), cardRoll: .random(in: 0..<1), among: cards)
            ?? HoloCard(id: Gallery.first, symbol: "globe.europe.africa.fill", name: T("Terre", "Earth"), rarity: .common, tint: 0x2E86FF, number: 1)
        #if DEBUG
        // Pour les captures : « -card trex » choisit la carte, « -rip 0.45 » fige la pochette tant de secondes après
        // qu'elle a été déchirée.
        if let wanted = UserDefaults.standard.string(forKey: "card"), let known = cards.first(where: { $0.id == wanted }) {
            card = known
        }
        if let at = UserDefaults.standard.string(forKey: "rip").flatMap({ Float($0) }) {
            pinned = max(0, at)
        }
        #endif
    }

    /// Fige la pochette `torn` secondes après la déchirure (pour les captures et les essais) ; `nil` la libère.
    func pin(_ torn: Float?) {
        lock.lock()
        pinned = torn.map { max(0, $0) }
        lock.unlock()
    }

    private func torn(_ now: TimeInterval) -> Float? {
        if let pinned { return pinned }
        guard let rippedAt else { return nil }
        return Float(max(0, now - rippedAt))
    }

    func frame(now: TimeInterval) -> Frame {
        lock.lock()
        defer { lock.unlock() }
        return Frame(serial: serial, card: card, torn: torn(now), entered: pinned == nil ? Float(max(0, now - bornAt)) : 1000)
    }

    func status(now: TimeInterval) -> PackStatus {
        lock.lock()
        defer { lock.unlock() }
        guard let torn = torn(now) else { return .sealed }
        guard torn >= CardPack.reveal else { return .opening }
        let cards = Cards.all
        return .open(card: card, new: fresh, found: album.count(among: cards), total: cards.count)
    }

    /// Déchire la pochette. Faux si elle l'est déjà. La carte entre dans la collection à cet instant.
    @discardableResult
    func rip(now: TimeInterval) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard rippedAt == nil, pinned == nil else { return false }
        rippedAt = now
        fresh = album.add(card.id)
        return true
    }

    /// Apporte une nouvelle pochette, avec une autre carte tirée au sort.
    func renew(now: TimeInterval, rarityRoll: Float = .random(in: 0..<1), cardRoll: Float = .random(in: 0..<1)) {
        let cards = Cards.all
        lock.lock()
        defer { lock.unlock() }
        guard pinned == nil else { return }
        if var next = Cards.pick(rarityRoll: rarityRoll, cardRoll: cardRoll, among: cards) {
            // Jamais deux fois de suite la même carte.
            if next.id == card.id, cards.count > 1, let at = cards.firstIndex(of: next) {
                next = cards[(at + 1) % cards.count]
            }
            card = next
        }
        serial += 1
        rippedAt = nil
        fresh = false
        bornAt = now
    }

    /// La scène vient d'être montrée : une pochette déjà ouverte est remplacée par une neuve.
    func rest(now: TimeInterval) {
        lock.lock()
        let open = rippedAt != nil
        lock.unlock()
        if open { renew(now: now) }
    }
}

enum CardPack {
    static let id = "pack"
    static let table = PackTable()
    /// Pour chercher un défaut d'affichage : ce que la scène dit d'elle-même, montré sous le bouton.
    static var built = 0
    private static let noteLock = NSLock()
    private static var noteText = ""
    static func note(_ text: String) {
        noteLock.lock()
        noteText = text
        noteLock.unlock()
    }
    static var noted: String {
        noteLock.lock()
        defer { noteLock.unlock() }
        return noteText
    }

    /// La pochette, dans le repère de l'objet (une hauteur d'objet = 1).
    static let width: Float = 0.5
    static let height: Float = 0.84
    static let depth: Float = 0.034
    /// Où passe la déchirure, de 0 (le bas) à 1 (le haut), et la part des bords soudés.
    static let tear: Float = 0.875
    static let crimp: Float = 0.09
    static let columns = 20
    /// La carte.
    static let cardWidth: Float = 0.4
    static let cardHeight: Float = 0.56
    static let cardGrown: Float = 1.3
    /// Le temps qu'il faut à la carte pour sortir, en secondes.
    static let reveal: Float = 1.6

    // MARK: Le mouvement

    /// Où sont les pièces à un instant donné.
    struct Pose: Equatable {
        /// La languette du haut : l'angle dont elle s'est levée (autour du bout droit de la déchirure), son
        /// envol, ses tours sur elle-même et ce qu'il en reste à voir.
        var stripSwing: Float = 0
        var stripShift = SIMD3<Float>(0, 0, 0)
        var stripTumble: Float = 0
        var stripAlpha: Float = 1
        /// La pochette : sa chute et ce qu'il en reste à voir.
        var packDrop: Float = 0
        var packAlpha: Float = 1
        /// La carte : visible ou non, la hauteur de son milieu, sa taille.
        var cardShown = false
        var cardLift: Float = 0.5
        var cardScale: Float = 1
        /// Les étincelles : de 0 (elles partent) à 1 (éteintes). Rien : pas d'étincelles.
        var sparks: Float?
    }

    static func smooth(_ x: Float) -> Float {
        let u = x.isFinite ? max(0, min(1, x)) : 0
        return u * u * (3 - 2 * u)
    }

    /// La pose `torn` secondes après la déchirure ; `nil` : la pochette fermée.
    static func pose(torn: Float?) -> Pose {
        var pose = Pose()
        guard let torn, torn.isFinite else { return pose }
        let t = max(0, torn)
        let flight = max(0, min(1, (t - 0.25) / 1.0))
        pose.stripSwing = -0.55 * smooth(t / 0.3)
        pose.stripShift = SIMD3<Float>(0.42 * flight, 0.5 * flight - 0.55 * flight * flight, 0.12 * flight)
        pose.stripTumble = 5 * flight
        pose.stripAlpha = 1 - smooth((flight - 0.55) / 0.45)
        pose.packDrop = -0.95 * smooth((t - 0.4) / 0.8)
        pose.packAlpha = 1 - smooth((t - 0.8) / 0.4)
        pose.cardShown = true
        let settle = smooth((t - 1.0) / 0.6)
        pose.cardLift = 0.5 + 0.2 * smooth((t - 0.3) / 0.6) - 0.2 * settle
        pose.cardScale = 1 + (cardGrown - 1) * settle
        if t >= 0.2, t <= 1.0 { pose.sparks = min(1, (t - 0.2) / 0.8) }
        return pose
    }

    /// De combien glisse le reflet : la direction de l'œil vue depuis l'objet, projetée sur sa droite et sur son
    /// haut. Chaque valeur va de -1 à 1 ; zéro quand l'œil est droit devant.
    static func sheen(right: SIMD3<Float>, up: SIMD3<Float>, toEye: SIMD3<Float>) -> SIMD2<Float> {
        let far = simd_length(toEye), wide = simd_length(right), tall = simd_length(up)
        guard far > 0.0001, wide > 0.0001, tall > 0.0001, far.isFinite, wide.isFinite, tall.isFinite else { return SIMD2<Float>(0, 0) }
        let dir = toEye / far
        return SIMD2<Float>(simd_dot(right / wide, dir), simd_dot(up / tall, dir))
    }

    // MARK: Les formes

    /// Le bombé de la pochette en un point (`u` de gauche à droite, `v` de bas en haut, de 0 à 1) : nul sur les
    /// bords soudés et sur les côtés, le plus fort au milieu.
    static func bulge(u: Float, v: Float) -> Float {
        let across = max(0, 1 - (2 * u - 1) * (2 * u - 1))
        let along = max(0, min(1, (v - crimp) / (1 - 2 * crimp)))
        return depth * pow(across, 0.6) * pow(max(0, sin(.pi * along)), 0.5)
    }

    /// Les dents des bords soudés, et le bord irrégulier de la déchirure (le même pour les deux morceaux).
    static func tooth(_ column: Int) -> Float { column % 2 == 0 ? 0.011 : -0.011 }

    static func jag(_ column: Int) -> Float {
        var dice = Dice(seed: 0x504F4348 &+ UInt64(max(0, column)))
        return (dice.unit() - 0.5) * 0.024
    }

    /// Un morceau d'une face de la pochette, de `from` à `to` (de 0, le bas, à 1, le haut). `front` : la face
    /// tournée vers le spectateur. `inner` : son envers, vu par l'ouverture. `origin` est retranché des points.
    static func sheet(from: Float, to: Float, rows: Int, front: Bool, inner: Bool = false,
                      origin: SIMD3<Float> = SIMD3<Float>(0, 0, 0)) -> SCNGeometry {
        let side: Float = front ? 1 : -1
        var points: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var coords: [CGPoint] = []
        for j in 0...rows {
            let v = from + (to - from) * Float(j) / Float(rows)
            for i in 0...columns {
                let u = Float(i) / Float(columns)
                var y = (v - 0.5) * height
                if v <= 0.0001 || v >= 0.9999 { y += tooth(i) } else if abs(v - tear) < 0.0001 { y += jag(i) }
                let z = side * bulge(u: u, v: v) * (inner ? 0.85 : 1)
                points.append(SCNVector3((u - 0.5) * width - origin.x, y - origin.y, z - origin.z))
                normals.append(SCNVector3(0, 0, inner ? -side : side))
                coords.append(CGPoint(x: CGFloat(front ? u : 1 - u), y: CGFloat(1 - v)))
            }
        }
        // Les triangles tournent dans le sens qui montre la face voulue.
        let faceForward = front != inner
        var indices: [Int32] = []
        for j in 0..<rows {
            for i in 0..<columns {
                let a = Int32(j * (columns + 1) + i), b = a + 1
                let d = Int32((j + 1) * (columns + 1) + i), c = d + 1
                indices += faceForward ? [a, b, c, a, c, d] : [a, c, b, a, d, c]
            }
        }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: points), SCNGeometrySource(normals: normals),
                                     SCNGeometrySource(textureCoordinates: coords)],
                           elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
    }

    // MARK: Les matières

    /// Une image imprimée, qui se voit sans lumière.
    static func printed(_ image: UIImage) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = image
        return m
    }

    static func plain(_ hex: UInt32) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = UIColor(hex: hex)
        return m
    }

    /// Le reflet : des bandes de couleur qui s'ajoutent à ce qui est dessous, et qui glissent.
    static func glint() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = CardArt.sheen
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.blendMode = .add
        m.writesToDepthBuffer = false
        return m
    }

    // MARK: La scène

    static func exhibit() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0x7A8CFF)
        e.silent = true
        table.rest(now: CACurrentMediaTime())
        let glint = CardPack.glint()
        let foil = plain(0xA9B8EA)
        let tearY = (tear - 0.5) * height

        // La pochette : le corps, et la languette du haut qui pivote au bout droit de la déchirure.
        let pack = SCNNode()
        pack.simdPosition = SIMD3<Float>(0, 0.5, 0)
        e.node.addChildNode(pack)
        let strip = SCNNode()
        let hinge = SIMD3<Float>(width / 2, tearY, 0)
        strip.simdPosition = hinge
        pack.addChildNode(strip)
        let front = printed(CardArt.packFront), back = printed(CardArt.packBack)
        for isFront in [true, false] {
            let skin = isFront ? front : back
            let body = sheet(from: 0, to: tear, rows: 14, front: isFront)
            part(body, skin, in: pack)
            part(sheet(from: 0, to: tear, rows: 14, front: isFront, inner: true), foil, in: pack)
            let top = sheet(from: tear, to: 1, rows: 3, front: isFront, origin: hinge)
            part(top, skin, in: strip)
            part(sheet(from: tear, to: 1, rows: 3, front: isFront, inner: true, origin: hinge), foil, in: strip)
            // Le reflet, juste au-dessus de l'impression.
            for (shape, parent) in [(body, pack), (top, strip)] {
                let shine = SCNNode(geometry: shape.copy() as? SCNGeometry)
                shine.geometry?.materials = [glint]
                shine.simdScale = SIMD3<Float>(1, 1, 1.04)
                shine.renderingOrder = 6
                parent.addChildNode(shine)
            }
        }

        // La carte : une tranche, deux faces imprimées, un reflet sur chacune.
        let card = SCNNode()
        card.isHidden = true
        e.node.addChildNode(card)
        let outline = UIBezierPath(roundedRect: CGRect(x: CGFloat(-cardWidth / 2), y: CGFloat(-cardHeight / 2),
                                                       width: CGFloat(cardWidth), height: CGFloat(cardHeight)), cornerRadius: 0.03)
        outline.flatness = 0.002
        part(SCNShape(path: outline, extrusionDepth: 0.01), plain(0x1A2A6B), in: card)
        let face = printed(CardArt.back)
        func side(_ skin: SCNMaterial, turned: Bool) {
            let plane = SCNPlane(width: CGFloat(cardWidth), height: CGFloat(cardHeight))
            plane.cornerRadius = 0.03
            plane.cornerSegmentCount = 8
            let holder = SCNNode()
            holder.eulerAngles = SCNVector3(0, turned ? Float.pi : 0, 0)
            card.addChildNode(holder)
            part(plane, skin, at: SIMD3<Float>(0, 0, 0.0056), in: holder)
            let shine = SCNNode(geometry: plane.copy() as? SCNGeometry)
            shine.geometry?.materials = [glint]
            shine.simdPosition = SIMD3<Float>(0, 0, 0.0062)
            shine.renderingOrder = 6
            holder.addChildNode(shine)
        }
        side(face, turned: false)
        side(printed(CardArt.back), turned: true)

        // Les étincelles de la déchirure.
        var dice = Dice(seed: 0x45544E43)
        let glow = Mat.glow(UIColor(hex: 0xFFE9A8), power: 2.6)
        var sparks: [(node: SCNNode, way: SIMD3<Float>)] = []
        for _ in 0..<14 {
            let spark = part(SCNSphere(radius: 0.007), glow, in: e.node)
            spark.isHidden = true
            let turn = (dice.unit() - 0.5) * 2.2
            sparks.append((spark, SIMD3<Float>(sin(turn) * 0.34, 0.2 + 0.22 * dice.unit(), (dice.unit() - 0.5) * 0.3)))
        }
        e.node.enumerateHierarchy { child, _ in child.castsShadow = false }

        // Pour chercher un défaut d'affichage sur les captures : garder la pochette, fixer la taille ou la hauteur de la carte.
        var keepPack = false
        var forcedScale: Float?
        var forcedLift: Float?
        #if DEBUG
        keepPack = UserDefaults.standard.string(forKey: "packkeep") == "1"
        forcedScale = UserDefaults.standard.string(forKey: "cardgrown").flatMap { Float($0) }
        forcedLift = UserDefaults.standard.string(forKey: "cardlift").flatMap { Float($0) }
        #endif
        var floorAlpha: Float?
        var noSheen = false
        var logging = false
        var calls = 0
        #if DEBUG
        floorAlpha = UserDefaults.standard.string(forKey: "packfloor").flatMap { Float($0) }
        noSheen = UserDefaults.standard.string(forKey: "nosheen") == "1"
        logging = UserDefaults.standard.string(forKey: "packlog") == "1"
        CardPack.built += 1
        #endif
        var shownSerial = -1
        e.animate = { [unowned e] _ in
            let now = CACurrentMediaTime()
            let frame = table.frame(now: now)
            if frame.serial != shownSerial {
                // Une nouvelle pochette : la carte qu'elle contient est imprimée.
                shownSerial = frame.serial
                face.diffuse.contents = CardArt.face(frame.card, total: Cards.all.count)
            }
            let pose = CardPack.pose(torn: frame.torn)

            // La pochette arrive d'en haut en grossissant, puis ne bouge plus tant qu'on ne la déchire pas.
            let arrived = smooth(frame.entered / 0.45)
            pack.simdPosition = SIMD3<Float>(0, 0.5 + pose.packDrop + 0.25 * (1 - arrived), 0)
            pack.simdScale = SIMD3<Float>(repeating: 0.7 + 0.3 * arrived)
            pack.opacity = CGFloat(pose.packAlpha * smooth(frame.entered / 0.2))
            pack.isHidden = pose.packAlpha <= 0.001
            // La languette est accrochée à la pochette : sa chute est retranchée, pour qu'elle s'envole sans elle.
            strip.simdPosition = hinge + pose.stripShift - SIMD3<Float>(0, pose.packDrop, 0)
            strip.eulerAngles = SCNVector3(pose.stripTumble * 0.8, 0, pose.stripSwing - pose.stripTumble * 0.6)
            strip.opacity = CGFloat(pose.stripAlpha)
            strip.isHidden = pose.stripAlpha <= 0.001

            card.isHidden = !pose.cardShown
            card.simdPosition = SIMD3<Float>(0, forcedLift ?? pose.cardLift, 0)
            card.simdScale = SIMD3<Float>(repeating: forcedScale ?? pose.cardScale)
            if keepPack {
                pack.isHidden = false
                pack.opacity = 0.5
            }
            if let floorAlpha {
                pack.isHidden = false
                strip.isHidden = false
                pack.opacity = CGFloat(max(floorAlpha, pose.packAlpha))
                strip.opacity = CGFloat(max(floorAlpha, pose.stripAlpha))
            }
            if noSheen {
                e.node.enumerateHierarchy { child, _ in
                    if child.renderingOrder == 6 { child.isHidden = true }
                }
            }
            calls += 1
            if logging {
                func f(_ v: Float) -> String { String(format: "%.2f", v) }
                let shown = pack.presentation, seen = card.presentation
                let world = card.simdConvertPosition(SIMD3<Float>(0, 0, 0), to: nil)
                var up: SCNNode? = e.node
                var depth = 0
                while let at = up?.parent { up = at; depth += 1 }
                CardPack.note("n\(calls) b\(CardPack.built) t\(frame.torn.map(f) ?? "nil") e\(f(min(999, frame.entered))) s\(frame.serial)"
                    + " | pack y\(f(pack.simdPosition.y))/\(f(shown.simdPosition.y)) o\(f(Float(pack.opacity)))/\(f(Float(shown.opacity))) h\(pack.isHidden ? 1 : 0)/\(shown.isHidden ? 1 : 0)"
                    + " | card y\(f(card.simdPosition.y))/\(f(seen.simdPosition.y)) k\(f(card.simdScale.x))/\(f(seen.simdScale.x)) h\(card.isHidden ? 1 : 0)/\(seen.isHidden ? 1 : 0) wy\(f(world.y))"
                    + " | root d\(depth) h\(e.node.isHidden ? 1 : 0) o\(f(Float(e.node.opacity))) kids\(card.childNodes.count)")
            }

            for spark in sparks {
                guard let p = pose.sparks else {
                    spark.node.isHidden = true
                    continue
                }
                spark.node.isHidden = false
                spark.node.simdPosition = SIMD3<Float>(0, 0.5 + tearY, 0) + spark.way * p - SIMD3<Float>(0, 0.2 * p * p, 0)
                spark.node.opacity = CGFloat(1 - p)
            }

            // Le reflet glisse avec le point de vue : l'œil suivi s'il y en a un, sinon un œil supposé devant.
            let middle = e.node.simdConvertPosition(SIMD3<Float>(0, 0.5, 0), to: nil)
            let eye = ViewerEye.shared.current ?? middle + SIMD3<Float>(0, 0.12, 0.4)
            let slide = CardPack.sheen(right: e.node.simdConvertVector(SIMD3<Float>(1, 0, 0), to: nil),
                                       up: e.node.simdConvertVector(SIMD3<Float>(0, 1, 0), to: nil), toEye: eye - middle)
            var shift = SCNMatrix4MakeRotation(0.45, 0, 0, 1)
            shift.m41 = 0.5 + 0.9 * slide.x + 0.3 * slide.y
            glint.diffuse.contentsTransform = shift
        }
        return e
    }
}

// MARK: - Les dessins

/// Les images de la pochette et des cartes, dessinées par l'app.
enum CardArt {
    static let packSize = CGSize(width: 512, height: 864)
    static let cardSize = CGSize(width: 512, height: 716)

    private static func paint(_ size: CGSize, _ body: (CGContext, CGSize) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { body($0.cgContext, size) }
    }

    private static func wash(_ c: CGContext, _ colors: [UIColor], _ stops: [CGFloat], from a: CGPoint, to b: CGPoint) {
        guard let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: stops) else { return }
        c.drawLinearGradient(fade, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private static func halo(_ c: CGContext, _ color: UIColor, at centre: CGPoint, radius: CGFloat) {
        let colors = [color.cgColor, color.withAlphaComponent(0).cgColor] as CFArray
        guard let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
        c.drawRadialGradient(fade, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: radius, options: [])
    }

    /// Écrit un texte au milieu d'un cadre, en le rapetissant s'il dépasse.
    private static func write(_ text: String, in box: CGRect, size: CGFloat, weight: UIFont.Weight, color: UIColor, spaced: CGFloat = 0) {
        var points = size
        var line = NSAttributedString(string: text)
        var needs = CGSize.zero
        for _ in 0..<12 {
            line = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: points, weight: weight),
                                                                  .foregroundColor: color, .kern: spaced])
            needs = line.size()
            if needs.width <= box.width || points <= 10 { break }
            points *= 0.9
        }
        line.draw(at: CGPoint(x: box.midX - needs.width / 2, y: box.midY - needs.height / 2))
    }

    private static func symbol(_ name: String, in box: CGRect, color: UIColor) {
        let setup = UIImage.SymbolConfiguration(pointSize: box.height, weight: .semibold)
        guard let image = UIImage(systemName: name, withConfiguration: setup)?.withTintColor(color, renderingMode: .alwaysOriginal),
              image.size.width > 0, image.size.height > 0 else { return }
        let fit = min(box.width / image.size.width, box.height / image.size.height)
        let size = CGSize(width: image.size.width * fit, height: image.size.height * fit)
        image.draw(in: CGRect(x: box.midX - size.width / 2, y: box.midY - size.height / 2, width: size.width, height: size.height))
    }

    /// Les bords soudés : de fines rayures, en haut et en bas.
    private static func crimps(_ c: CGContext, _ size: CGSize) {
        let band = size.height * CGFloat(CardPack.crimp)
        for top in [true, false] {
            let y = top ? 0 : size.height - band
            var x: CGFloat = 0
            var light = true
            while x < size.width {
                c.setFillColor((light ? UIColor.white.withAlphaComponent(0.3) : UIColor.black.withAlphaComponent(0.22)).cgColor)
                c.fill(CGRect(x: x, y: y, width: 7, height: band))
                x += 7
                light.toggle()
            }
            c.setFillColor(UIColor.white.withAlphaComponent(0.55).cgColor)
            c.fill(CGRect(x: 0, y: top ? band - 2 : y, width: size.width, height: 2))
        }
    }

    /// Le devant de la pochette : un papier brillant bleu et violet, des rayons, les objets en semis, un écusson.
    static let packFront: UIImage = paint(packSize) { c, size in
        wash(c, [UIColor(hex: 0x2A1B8F), UIColor(hex: 0x6A3DF0), UIColor(hex: 0x19B8FF), UIColor(hex: 0x10307A)], [0, 0.38, 0.72, 1],
             from: .zero, to: CGPoint(x: size.width * 0.3, y: size.height))
        let centre = CGPoint(x: size.width / 2, y: size.height * 0.47)
        // Les rayons.
        c.setFillColor(UIColor.white.withAlphaComponent(0.075).cgColor)
        for k in 0..<18 {
            let a = CGFloat(k) / 18 * 2 * .pi, w: CGFloat = 0.085
            c.move(to: centre)
            c.addLine(to: CGPoint(x: centre.x + cos(a - w) * 900, y: centre.y + sin(a - w) * 900))
            c.addLine(to: CGPoint(x: centre.x + cos(a + w) * 900, y: centre.y + sin(a + w) * 900))
            c.closePath()
            c.fillPath()
        }
        halo(c, UIColor(hex: 0xFFFFFF, alpha: 0.4), at: centre, radius: 300)
        // Les objets, en semis autour de l'écusson.
        let scatter: [(String, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            ("globe.europe.africa.fill", 0.24, 0.2, 118, -0.25), ("moon.stars.fill", 0.76, 0.19, 104, 0.3),
            ("sparkles", 0.5, 0.29, 76, 0), ("diamond.fill", 0.16, 0.42, 70, 0.35), ("gyroscope", 0.85, 0.41, 78, -0.2),
            ("pawprint.fill", 0.22, 0.7, 96, -0.35), ("airplane.departure", 0.76, 0.69, 104, 0.2),
            ("tree.fill", 0.5, 0.82, 84, 0.1), ("hurricane", 0.86, 0.84, 64, 0), ("light.beacon.max.fill", 0.13, 0.85, 60, 0.15),
        ]
        for (name, x, y, side, turn) in scatter {
            c.saveGState()
            c.translateBy(x: size.width * x, y: size.height * y)
            c.rotate(by: turn)
            symbol(name, in: CGRect(x: -side / 2 + 4, y: -side / 2 + 5, width: side, height: side), color: UIColor(hex: 0x1B1464, alpha: 0.45))
            symbol(name, in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side), color: UIColor(hex: 0xFFF3C4))
            c.restoreGState()
        }
        // L'écusson.
        let badge = CGRect(x: 56, y: size.height * 0.47 - 84, width: size.width - 112, height: 168)
        let shield = UIBezierPath(roundedRect: badge, cornerRadius: 40)
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: 8), blur: 18, color: UIColor.black.withAlphaComponent(0.45).cgColor)
        UIColor(hex: 0xFFB93D).setFill()
        shield.fill()
        c.restoreGState()
        c.saveGState()
        shield.addClip()
        wash(c, [UIColor(hex: 0xFFE889), UIColor(hex: 0xFFB93D), UIColor(hex: 0xFF8A2E)], [0, 0.55, 1],
             from: CGPoint(x: 0, y: badge.minY), to: CGPoint(x: 0, y: badge.maxY))
        c.restoreGState()
        UIColor.white.setStroke()
        shield.lineWidth = 5
        shield.stroke()
        write("FOLD HOLO", in: CGRect(x: badge.minX + 16, y: badge.minY + 18, width: badge.width - 32, height: 84), size: 60, weight: .black,
              color: UIColor(hex: 0x1B1464), spaced: 1)
        write(T("CARTES", "CARDS"), in: CGRect(x: badge.minX + 16, y: badge.minY + 98, width: badge.width - 32, height: 50), size: 34, weight: .heavy,
              color: UIColor(hex: 0x4A2BB8), spaced: 6)
        // Un reflet en travers, puis les bords soudés.
        c.saveGState()
        c.rotate(by: -0.5)
        c.setFillColor(UIColor.white.withAlphaComponent(0.1).cgColor)
        c.fill(CGRect(x: -400, y: 330, width: 1400, height: 70))
        c.fill(CGRect(x: -400, y: 430, width: 1400, height: 22))
        c.restoreGState()
        crimps(c, size)
    }

    /// Le dos de la pochette : argenté, avec sa soudure au milieu.
    static let packBack: UIImage = paint(packSize) { c, size in
        wash(c, [UIColor(hex: 0xD5DDFF), UIColor(hex: 0x98A6EE), UIColor(hex: 0xC3CCFF), UIColor(hex: 0x6F7DD6)], [0, 0.4, 0.62, 1],
             from: .zero, to: CGPoint(x: size.width, y: size.height))
        // La soudure : une bande rabattue au milieu.
        c.setFillColor(UIColor.white.withAlphaComponent(0.28).cgColor)
        c.fill(CGRect(x: size.width / 2 - 26, y: 0, width: 52, height: size.height))
        c.setFillColor(UIColor(hex: 0x3A4AA8, alpha: 0.5).cgColor)
        c.fill(CGRect(x: size.width / 2 - 27, y: 0, width: 2, height: size.height))
        c.fill(CGRect(x: size.width / 2 + 25, y: 0, width: 2, height: size.height))
        symbol("sparkles", in: CGRect(x: size.width / 2 - 150, y: size.height * 0.26, width: 110, height: 110), color: UIColor(hex: 0x2A1B8F, alpha: 0.75))
        write("FOLD HOLO", in: CGRect(x: 40, y: size.height * 0.62, width: size.width / 2 - 80, height: 50), size: 30, weight: .black,
              color: UIColor(hex: 0x2A1B8F), spaced: 1)
        write(T("1 carte holographique", "1 holographic card"), in: CGRect(x: size.width / 2 + 40, y: size.height * 0.62, width: size.width / 2 - 80, height: 50),
              size: 20, weight: .semibold, color: UIColor(hex: 0x2A1B8F))
        crimps(c, size)
    }

    /// Le reflet : des bandes de couleur sur du noir, qui se répètent sans couture.
    static let sheen: UIImage = paint(CGSize(width: 256, height: 8)) { c, size in
        wash(c, [.black, UIColor(hex: 0x241080), UIColor(hex: 0x0E6E8C), UIColor(hex: 0x9AA8B0), UIColor(hex: 0x8C7430), UIColor(hex: 0x80204C), .black],
             [0, 0.3, 0.42, 0.5, 0.58, 0.7, 1], from: .zero, to: CGPoint(x: size.width, y: 0))
    }

    /// Le dos des cartes : bleu, des cadres emboîtés, une étoile au milieu.
    static let back: UIImage = paint(cardSize) { c, size in
        wash(c, [UIColor(hex: 0x0A1E7A), UIColor(hex: 0x1D5BFF), UIColor(hex: 0x0A1E7A)], [0, 0.5, 1], from: .zero, to: CGPoint(x: size.width, y: size.height))
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        halo(c, UIColor(hex: 0x58C8FF, alpha: 0.55), at: centre, radius: 300)
        for k in 0..<11 {
            let inset = 22 + CGFloat(k) * 21
            let ring = UIBezierPath(roundedRect: CGRect(x: inset, y: inset * 1.3, width: size.width - 2 * inset, height: size.height - 2.6 * inset),
                                    cornerRadius: max(14, 60 - CGFloat(k) * 4))
            UIColor(hex: 0x8FE3FF, alpha: 0.75 - CGFloat(k) * 0.05).setStroke()
            ring.lineWidth = 2.5
            ring.stroke()
        }
        symbol("sparkles", in: CGRect(x: centre.x - 62, y: centre.y - 62, width: 124, height: 124), color: UIColor(hex: 0xE8FAFF))
        write("FOLD HOLO", in: CGRect(x: 60, y: size.height - 86, width: size.width - 120, height: 40), size: 24, weight: .black,
              color: UIColor(hex: 0xBFEFFF), spaced: 5)
    }

    /// Le cadre d'une carte, selon sa rareté.
    static func frame(_ rarity: HoloCard.Rarity) -> [UIColor] {
        switch rarity {
        case .common: return [UIColor(hex: 0xC9DAFF), UIColor(hex: 0x6E8BD8), UIColor(hex: 0xDCE7FF), UIColor(hex: 0x6E8BD8)]
        case .rare: return [UIColor(hex: 0x39D5FF), UIColor(hex: 0x7A5CFF), UIColor(hex: 0xFF4FA3), UIColor(hex: 0x39D5FF)]
        case .legendary: return [UIColor(hex: 0xFFE27A), UIColor(hex: 0xFF8A3D), UIColor(hex: 0xFF4FA3), UIColor(hex: 0x7A5CFF), UIColor(hex: 0x39D5FF), UIColor(hex: 0xFFE27A)]
        }
    }

    /// Le devant d'une carte : un cadre brillant, l'objet, son nom, sa rareté, son numéro sur `total`.
    static func face(_ card: HoloCard, total: Int) -> UIImage {
        paint(cardSize) { c, size in
            let colors = frame(card.rarity)
            wash(c, colors, colors.indices.map { CGFloat($0) / CGFloat(colors.count - 1) }, from: .zero, to: CGPoint(x: size.width, y: size.height))
            // Le fond : la couleur de la carte, qui s'éteint vers le bas.
            let panel = UIBezierPath(roundedRect: CGRect(x: 18, y: 18, width: size.width - 36, height: size.height - 36), cornerRadius: 30)
            c.saveGState()
            panel.addClip()
            UIColor(hex: 0x070B18).setFill()
            c.fill(CGRect(origin: .zero, size: size))
            let tint = UIColor(hex: card.tint)
            wash(c, [tint.withAlphaComponent(0.6), tint.withAlphaComponent(0.12), tint.withAlphaComponent(0)], [0, 0.55, 1],
                 from: .zero, to: CGPoint(x: 0, y: size.height))
            let centre = CGPoint(x: size.width / 2, y: 290)
            halo(c, tint.withAlphaComponent(0.85), at: centre, radius: 230)
            halo(c, UIColor.white.withAlphaComponent(0.35), at: centre, radius: 120)
            c.restoreGState()
            UIColor.white.withAlphaComponent(0.35).setStroke()
            let line = UIBezierPath(roundedRect: CGRect(x: 30, y: 30, width: size.width - 60, height: size.height - 60), cornerRadius: 22)
            line.lineWidth = 2
            line.stroke()

            // L'en-tête : le numéro et la marque.
            let number = "N° " + String(card.number) + " / " + String(total)
            write(number, in: CGRect(x: 48, y: 44, width: 170, height: 34), size: 22, weight: .bold, color: UIColor.white.withAlphaComponent(0.85))
            write("FOLD HOLO", in: CGRect(x: size.width - 218, y: 44, width: 170, height: 34), size: 20, weight: .black,
                  color: UIColor.white.withAlphaComponent(0.85), spaced: 2)

            // L'objet.
            let art = CGRect(x: centre.x - 125, y: centre.y - 125, width: 250, height: 250)
            symbol(card.symbol, in: art.offsetBy(dx: 5, dy: 7), color: UIColor.black.withAlphaComponent(0.4))
            symbol(card.symbol, in: art, color: .white)

            // Le nom, dans un bandeau.
            let band = UIBezierPath(roundedRect: CGRect(x: 44, y: 486, width: size.width - 88, height: 86), cornerRadius: 22)
            UIColor.white.withAlphaComponent(0.14).setFill()
            band.fill()
            write(card.name, in: CGRect(x: 60, y: 486, width: size.width - 120, height: 86), size: 44, weight: .heavy, color: .white)

            // La rareté : des étoiles et son nom.
            let stars = String(repeating: "★", count: card.rarity.rawValue + 1)
            write(stars, in: CGRect(x: 60, y: 588, width: size.width - 120, height: 40), size: 32, weight: .bold, color: UIColor(hex: 0xFFD86B), spaced: 6)
            write(card.rarity.name.uppercased(), in: CGRect(x: 60, y: 628, width: size.width - 120, height: 34), size: 20, weight: .heavy,
                  color: UIColor.white.withAlphaComponent(0.8), spaced: 4)
        }
    }
}

// MARK: - Le bouton

/// Le bouton de la pochette, en bas de la moitié à plat : la déchirer, puis en ouvrir une autre. Une fois la carte
/// sortie, une ligne dit laquelle c'est et où en est la collection.
struct PackBar: View {
    let touched: () -> Void

    init(touched: @escaping () -> Void) {
        self.touched = touched
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            let status = CardPack.table.status(now: CACurrentMediaTime())
            VStack(spacing: 8) {
                if !CardPack.noted.isEmpty {
                    Text(CardPack.noted)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(Color.black)
                }
                if case .open(let card, let new, let found, let total) = status {
                    VStack(spacing: 2) {
                        Text(card.name + " · " + card.rarity.name + " · " + (new ? T("Nouvelle carte !", "New card!") : T("Déjà trouvée", "Already found")))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(new ? Color(hex: 0xFFD86B) : Color.white.opacity(0.85))
                        Text(TF("%@ / %@ cartes", "%@ / %@ cards", String(found), String(total)))
                            .font(.caption)
                            .foregroundStyle(Color.white.opacity(0.6))
                            .monospacedDigit()
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.55)))
                }
                Button {
                    let now = CACurrentMediaTime()
                    if status == .sealed {
                        if CardPack.table.rip(now: now) {
                            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                            SoundBoard.shared.play(.holoRise, volume: 0.5)
                        }
                    } else {
                        CardPack.table.renew(now: now)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    touched()
                } label: {
                    Label(status == .sealed ? T("Déchirer la pochette", "Rip the pack") : T("Ouvrir une autre", "Rip another"),
                          systemImage: status == .sealed ? "chevron.right.2" : "arrow.counterclockwise")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(hex: 0x1B1464))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Color(hex: 0xDCE4FF)))
                }
                .buttonStyle(.plain)
                .disabled(status == .opening)
                .opacity(status == .opening ? 0.45 : 1)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: 420)
        }
    }
}
