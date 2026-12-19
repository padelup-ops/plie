import SceneKit
import XCTest
import simd
@testable import Holofold

/// La pochette surprise : le tirage des cartes, la collection, le mouvement de la déchirure et la scène.
final class CardPackTests: XCTestCase {
    private var suite = ""

    override func tearDown() {
        if !suite.isEmpty { UserDefaults().removePersistentDomain(forName: suite) }
        CardPack.table.pin(nil)
        ViewerEye.shared.set(nil)
        super.tearDown()
    }

    /// Une collection vide, rangée à part des réglages de l'app.
    private func album() -> CardAlbum {
        suite = "holofold.tests.cards." + UUID().uuidString
        return CardAlbum(store: UserDefaults(suiteName: suite) ?? .standard)
    }

    // MARK: Les cartes

    func testThereIsOneCardPerObject() {
        let cards = Cards.all
        XCTAssertEqual(cards.count, Gallery.all.count - 2, "tous les objets, sauf la pochette et le cube de test")
        XCTAssertEqual(Set(cards.map(\.id)).count, cards.count)
        XCTAssertEqual(cards.map(\.number), Array(1...cards.count))
        XCTAssertFalse(cards.contains { $0.id == CardPack.id || $0.id == TestCube.id })
        for rarity in HoloCard.Rarity.allCases {
            XCTAssertTrue(cards.contains { $0.rarity == rarity }, "\(rarity)")
            XCTAssertFalse(rarity.name.isEmpty)
        }
        XCTAssertEqual(cards.first { $0.id == "trex" }?.rarity, .legendary)
        XCTAssertEqual(cards.first { $0.id == "earth" }?.rarity, .common)
        XCTAssertEqual(cards.first { $0.id == "planet" }?.rarity, .rare)
        XCTAssertEqual(cards.first { $0.id == "earth" }?.name, Gallery.all.first?.name)
        // Les parts des raretés font un tout.
        XCTAssertEqual(HoloCard.Rarity.allCases.reduce(0) { $0 + $1.share }, 1, accuracy: 1e-5)
    }

    func testTheDrawFollowsTheRarities() {
        let cards = Cards.all
        XCTAssertEqual(Cards.pick(rarityRoll: 0, cardRoll: 0, among: cards)?.rarity, .common)
        XCTAssertEqual(Cards.pick(rarityRoll: 0.59, cardRoll: 0.5, among: cards)?.rarity, .common)
        XCTAssertEqual(Cards.pick(rarityRoll: 0.61, cardRoll: 0.5, among: cards)?.rarity, .rare)
        XCTAssertEqual(Cards.pick(rarityRoll: 0.89, cardRoll: 0.5, among: cards)?.rarity, .rare)
        XCTAssertEqual(Cards.pick(rarityRoll: 0.91, cardRoll: 0.5, among: cards)?.rarity, .legendary)
        XCTAssertEqual(Cards.pick(rarityRoll: 1, cardRoll: 1, among: cards)?.rarity, .legendary)
        // Dans une rareté, le second tirage parcourt toutes les cartes, de la première à la dernière.
        let common = cards.filter { $0.rarity == .common }
        XCTAssertEqual(Cards.pick(rarityRoll: 0.1, cardRoll: 0, among: cards), common.first)
        XCTAssertEqual(Cards.pick(rarityRoll: 0.1, cardRoll: 0.9999, among: cards), common.last)
        var seen = Set<String>()
        for k in 0..<200 { seen.insert(Cards.pick(rarityRoll: 0.1, cardRoll: Float(k) / 200, among: cards)?.id ?? "") }
        XCTAssertEqual(seen, Set(common.map(\.id)))
        // Des tirages hors bornes ou illisibles donnent quand même une carte ; une liste vide, rien.
        XCTAssertNotNil(Cards.pick(rarityRoll: .nan, cardRoll: -3, among: cards))
        XCTAssertNil(Cards.pick(rarityRoll: 0.5, cardRoll: 0.5, among: []))
        // Aucune carte de la rareté tirée : toutes sont en jeu.
        XCTAssertEqual(Cards.pick(rarityRoll: 0.95, cardRoll: 0, among: common), common.first)
    }

    func testTheAlbumRemembersWhatWasFound() {
        let first = album()
        let cards = Cards.all
        XCTAssertEqual(first.count(among: cards), 0)
        XCTAssertFalse(first.has("earth"))
        XCTAssertTrue(first.add("earth"), "nouvelle")
        XCTAssertFalse(first.add("earth"), "déjà trouvée")
        XCTAssertTrue(first.add("moon"))
        XCTAssertTrue(first.add("objet-retiré"))
        XCTAssertEqual(first.count(among: cards), 2, "une carte qui n'existe plus n'est pas comptée")
        // Relue après une fermeture de l'app.
        let again = CardAlbum(store: UserDefaults(suiteName: suite) ?? .standard)
        XCTAssertTrue(again.has("earth"))
        XCTAssertTrue(again.has("moon"))
        XCTAssertEqual(again.count(among: cards), 2)
    }

    // MARK: La pochette

    func testThePackIsRippedOnceThenReplaced() {
        let cards = Cards.all
        guard let earth = cards.first(where: { $0.id == "earth" }) else { return XCTFail("pas de carte Terre") }
        let table = PackTable(album: album(), first: earth)
        XCTAssertEqual(table.status(now: 100), .sealed)
        XCTAssertNil(table.frame(now: 100).torn)
        XCTAssertEqual(table.frame(now: 100).card, earth)
        XCTAssertEqual(table.album.count(among: cards), 0, "rien n'est trouvé tant que la pochette est fermée")

        XCTAssertTrue(table.rip(now: 100))
        XCTAssertFalse(table.rip(now: 100.5), "déjà déchirée")
        XCTAssertEqual(table.status(now: 100.5), .opening)
        XCTAssertEqual(table.frame(now: 100.5).torn ?? -1, 0.5, accuracy: 1e-4)
        XCTAssertEqual(table.status(now: 100 + Double(CardPack.reveal) + 0.1), .open(card: earth, new: true, found: 1, total: cards.count))
        XCTAssertTrue(table.album.has("earth"))

        // Une autre pochette : fermée, un numéro de plus, une autre carte.
        let before = table.frame(now: 103).serial
        table.renew(now: 103, rarityRoll: 0.1, cardRoll: 0)
        let next = table.frame(now: 103.2)
        XCTAssertEqual(next.serial, before + 1)
        XCTAssertNil(next.torn)
        XCTAssertEqual(next.entered, 0.2, accuracy: 1e-3)
        XCTAssertEqual(table.status(now: 103.2), .sealed)
        XCTAssertEqual(next.card, cards[1], "le tirage redonnait la Terre : jamais deux fois de suite la même carte, c'est la suivante")

        // La même carte, retrouvée plus tard, n'est plus nouvelle.
        XCTAssertTrue(table.rip(now: 104))
        table.renew(now: 107, rarityRoll: 0.1, cardRoll: 0)
        XCTAssertEqual(table.frame(now: 107).card, earth)
        XCTAssertTrue(table.rip(now: 108))
        XCTAssertEqual(table.status(now: 112), .open(card: earth, new: false, found: 2, total: cards.count))
    }

    func testAShownPackIsSealedAgainAndCanBeFrozenForAScreenshot() {
        let table = PackTable(album: album())
        // La scène revient alors que la pochette était ouverte : une neuve l'attend.
        table.rip(now: 10)
        table.rest(now: 20)
        XCTAssertEqual(table.status(now: 20), .sealed)
        XCTAssertEqual(table.frame(now: 20).serial, 1)
        table.rest(now: 30)
        XCTAssertEqual(table.frame(now: 30).serial, 1, "une pochette fermée reste là")

        // Figée pour une capture : rien ne bouge, rien n'entre dans la collection.
        table.pin(0.45)
        XCTAssertEqual(table.frame(now: 999).torn, 0.45)
        XCTAssertEqual(table.status(now: 999), .opening)
        XCTAssertFalse(table.rip(now: 999))
        table.renew(now: 999)
        XCTAssertEqual(table.frame(now: 999).serial, 1)
        table.pin(5)
        if case .open(_, let new, let found, _) = table.status(now: 0) {
            XCTAssertFalse(new)
            XCTAssertEqual(found, 1, "seule la pochette vraiment déchirée a compté")
        } else {
            XCTFail("la pochette devrait être ouverte")
        }
        table.pin(nil)
        XCTAssertEqual(table.status(now: 30), .sealed)
    }

    // MARK: Le mouvement

    func testTheSealedPackHidesItsCard() {
        let sealed = CardPack.pose(torn: nil)
        XCTAssertEqual(sealed, CardPack.Pose())
        XCTAssertFalse(sealed.cardShown)
        XCTAssertEqual(sealed.packAlpha, 1)
        XCTAssertEqual(sealed.stripAlpha, 1)
        XCTAssertEqual(sealed.stripSwing, 0)
        XCTAssertNil(sealed.sparks)
        XCTAssertEqual(CardPack.pose(torn: .nan), sealed)
        // À l'instant de la déchirure, rien n'a encore bougé.
        let start = CardPack.pose(torn: 0)
        XCTAssertTrue(start.cardShown)
        XCTAssertEqual(start.stripSwing, 0)
        XCTAssertEqual(start.packDrop, 0)
        XCTAssertEqual(start.cardLift, sealed.cardLift)
        XCTAssertEqual(CardPack.pose(torn: -2), start)
    }

    func testTheTopFliesOffTheCardComesOutAndThePackFalls() {
        var last = CardPack.pose(torn: 0)
        var highest: Float = 0
        for k in 1...200 {
            let t = Float(k) * 0.01
            let pose = CardPack.pose(torn: t)
            // La languette se lève puis s'en va vers la droite ; la pochette ne remonte jamais.
            XCTAssertLessThanOrEqual(pose.stripSwing, last.stripSwing + 1e-5)
            XCTAssertGreaterThanOrEqual(pose.stripShift.x, last.stripShift.x - 1e-5)
            XCTAssertLessThanOrEqual(pose.packDrop, last.packDrop + 1e-5)
            XCTAssertLessThanOrEqual(pose.packAlpha, last.packAlpha + 1e-5)
            XCTAssertGreaterThanOrEqual(pose.cardScale, last.cardScale - 1e-5)
            for value in [pose.stripAlpha, pose.packAlpha] {
                XCTAssertGreaterThanOrEqual(value, 0)
                XCTAssertLessThanOrEqual(value, 1)
            }
            if let sparks = pose.sparks {
                XCTAssertGreaterThanOrEqual(sparks, 0)
                XCTAssertLessThanOrEqual(sparks, 1)
            }
            highest = max(highest, pose.cardLift)
            last = pose
        }
        // La carte monte hors de la pochette, puis revient se poser au milieu, plus grande.
        XCTAssertEqual(highest, 0.7, accuracy: 0.01)
        let done = CardPack.pose(torn: CardPack.reveal)
        XCTAssertEqual(done.cardLift, 0.5, accuracy: 1e-4)
        XCTAssertEqual(done.cardScale, CardPack.cardGrown, accuracy: 1e-4)
        XCTAssertEqual(done.packAlpha, 0)
        XCTAssertEqual(done.stripAlpha, 0)
        XCTAssertNil(done.sparks)
        XCTAssertEqual(CardPack.pose(torn: 60), done, "ensuite plus rien ne bouge")
        // La carte grandie tient dans la hauteur de l'objet.
        XCTAssertLessThanOrEqual(done.cardLift + CardPack.cardHeight * done.cardScale / 2, 1)
        XCTAssertGreaterThanOrEqual(done.cardLift - CardPack.cardHeight * done.cardScale / 2, 0)
        XCTAssertEqual(CardPack.smooth(0.5), 0.5)
        XCTAssertEqual(CardPack.smooth(7), 1)
        XCTAssertEqual(CardPack.smooth(.nan), 0)
    }

    func testTheSheenSlidesWithTheViewpoint() {
        let right = SIMD3<Float>(1, 0, 0), up = SIMD3<Float>(0, 1, 0)
        XCTAssertEqual(CardPack.sheen(right: right, up: up, toEye: SIMD3<Float>(0, 0, 0.4)), SIMD2<Float>(0, 0))
        let fromRight = CardPack.sheen(right: right, up: up, toEye: SIMD3<Float>(0.3, 0, 0.4))
        XCTAssertEqual(fromRight.x, 0.6, accuracy: 1e-4)
        XCTAssertEqual(fromRight.y, 0, accuracy: 1e-6)
        XCTAssertEqual(CardPack.sheen(right: right, up: up, toEye: SIMD3<Float>(-0.3, 0, 0.4)).x, -0.6, accuracy: 1e-4)
        XCTAssertEqual(CardPack.sheen(right: right, up: up, toEye: SIMD3<Float>(0, 0.4, 0.3)).y, 0.8, accuracy: 1e-4)
        // L'objet agrandi ou tourné : seules les directions comptent.
        XCTAssertEqual(CardPack.sheen(right: right * 0.08, up: up * 0.08, toEye: SIMD3<Float>(3, 0, 4)).x, 0.6, accuracy: 1e-4)
        XCTAssertEqual(CardPack.sheen(right: SIMD3<Float>(0, 0, -1), up: up, toEye: SIMD3<Float>(0, 0, 0.4)).x, -1, accuracy: 1e-5)
        XCTAssertEqual(CardPack.sheen(right: right, up: up, toEye: SIMD3<Float>(0, 0, 0)), SIMD2<Float>(0, 0))
        XCTAssertEqual(CardPack.sheen(right: SIMD3<Float>(0, 0, 0), up: up, toEye: SIMD3<Float>(1, 0, 0)), SIMD2<Float>(0, 0))
    }

    // MARK: Les formes et les dessins

    func testThePackIsFlatAtItsSealsAndRoundInTheMiddle() {
        XCTAssertEqual(CardPack.bulge(u: 0.5, v: 0.5), CardPack.depth, accuracy: 1e-5)
        XCTAssertEqual(CardPack.bulge(u: 0, v: 0.5), 0)
        XCTAssertEqual(CardPack.bulge(u: 1, v: 0.5), 0, accuracy: 1e-6)
        XCTAssertEqual(CardPack.bulge(u: 0.5, v: 0.02), 0)
        XCTAssertEqual(CardPack.bulge(u: 0.5, v: 0.98), 0, accuracy: 1e-4)
        XCTAssertGreaterThan(CardPack.bulge(u: 0.5, v: 0.3), CardPack.bulge(u: 0.2, v: 0.3))
        // La carte tient à l'intérieur : la pochette est plus large et plus haute qu'elle.
        XCTAssertLessThan(CardPack.cardWidth, CardPack.width)
        XCTAssertLessThan(CardPack.cardHeight, CardPack.height * CardPack.tear)
        // Les deux morceaux ont le même bord déchiré.
        XCTAssertEqual(CardPack.jag(7), CardPack.jag(7))
        XCTAssertLessThanOrEqual(abs(CardPack.jag(3)), 0.012)
        XCTAssertEqual(CardPack.tooth(0), -CardPack.tooth(1))

        let body = CardPack.sheet(from: 0, to: CardPack.tear, rows: 14, front: true)
        XCTAssertEqual(body.sources(for: .vertex).first?.vectorCount, (CardPack.columns + 1) * 15)
        XCTAssertEqual(body.sources(for: .texcoord).first?.vectorCount, (CardPack.columns + 1) * 15)
        XCTAssertEqual(body.elements.first?.primitiveCount, 2 * CardPack.columns * 14)
        let box = body.boundingBox
        XCTAssertEqual(box.max.x - box.min.x, CardPack.width, accuracy: 1e-4)
        XCTAssertEqual(box.max.z, CardPack.depth, accuracy: 2e-3)
        XCTAssertEqual(box.min.z, 0, accuracy: 1e-5, "le devant ne passe pas derrière")
        let behind = CardPack.sheet(from: 0, to: CardPack.tear, rows: 14, front: false).boundingBox
        XCTAssertEqual(behind.min.z, -CardPack.depth, accuracy: 2e-3)
        XCTAssertEqual(behind.max.z, 0, accuracy: 1e-5)
        // La languette, ramenée à sa charnière.
        let hinge = SIMD3<Float>(CardPack.width / 2, (CardPack.tear - 0.5) * CardPack.height, 0)
        let top = CardPack.sheet(from: CardPack.tear, to: 1, rows: 3, front: true, origin: hinge).boundingBox
        XCTAssertEqual(top.max.x, 0, accuracy: 1e-5)
        XCTAssertEqual(top.min.x, -CardPack.width, accuracy: 1e-4)
    }

    func testTheArtIsDrawnAtTheRightSize() {
        XCTAssertEqual(CardArt.packFront.size, CardArt.packSize)
        XCTAssertEqual(CardArt.packBack.size, CardArt.packSize)
        XCTAssertEqual(CardArt.back.size, CardArt.cardSize)
        XCTAssertEqual(CardArt.sheen.size.width, 256)
        // Les images ont les proportions des formes qu'elles habillent, à peu de chose près.
        XCTAssertEqual(Float(CardArt.packSize.width / CardArt.packSize.height), CardPack.width / CardPack.height, accuracy: 0.01)
        XCTAssertEqual(Float(CardArt.cardSize.width / CardArt.cardSize.height), CardPack.cardWidth / CardPack.cardHeight, accuracy: 0.01)
        let cards = Cards.all
        for card in cards {
            let face = CardArt.face(card, total: cards.count)
            XCTAssertEqual(face.size, CardArt.cardSize, card.id)
            XCTAssertNotNil(UIImage(systemName: card.symbol), "le symbole de \(card.id) existe")
        }
        for rarity in HoloCard.Rarity.allCases { XCTAssertGreaterThanOrEqual(CardArt.frame(rarity).count, 2) }
    }

    // MARK: La scène

    func testTheSceneShowsThePackThenTheCard() {
        CardPack.table.pin(nil)
        let scene = Gallery.build(CardPack.id)
        XCTAssertFalse(scene.still, "elle se tourne du doigt comme les autres objets")
        XCTAssertTrue(scene.silent)
        XCTAssertTrue(Gallery.isFree(CardPack.id))
        XCTAssertTrue(Gallery.all.contains { $0.id == CardPack.id })
        var hiddenSealed = 0, shownSealed = 0
        scene.animate?(0)
        scene.node.enumerateHierarchy { node, _ in
            guard node.geometry != nil else { return }
            var up: SCNNode? = node
            var hidden = false
            while let at = up {
                if at.isHidden { hidden = true }
                up = at.parent
            }
            if hidden { hiddenSealed += 1 } else { shownSealed += 1 }
        }
        // Fermée : la pochette se voit (douze pièces : deux faces, leurs envers et leurs reflets, en deux morceaux),
        // la carte et les étincelles non.
        XCTAssertEqual(shownSealed, 12)
        XCTAssertEqual(hiddenSealed, 5 + 14)

        // Ouverte : il ne reste que la carte (sa tranche, ses deux faces et leurs reflets).
        CardPack.table.pin(CardPack.reveal + 1)
        scene.animate?(1)
        var shownOpen = 0
        var card: SCNNode?
        scene.node.enumerateHierarchy { node, _ in
            guard node.geometry != nil else { return }
            var up: SCNNode? = node
            var hidden = false
            while let at = up {
                if at.isHidden { hidden = true }
                up = at.parent
            }
            if !hidden {
                shownOpen += 1
                if node.geometry is SCNShape { card = node.parent }
            }
        }
        XCTAssertEqual(shownOpen, 5)
        XCTAssertEqual(card?.simdPosition.y ?? 0, 0.5, accuracy: 1e-4)
        XCTAssertEqual(card?.simdScale.x ?? 0, CardPack.cardGrown, accuracy: 1e-4)

        // En plein milieu : la languette s'envole, les étincelles partent, la carte sort.
        CardPack.table.pin(0.6)
        scene.animate?(2)
        var sparks = 0
        scene.node.enumerateHierarchy { node, _ in
            if node.geometry is SCNSphere, node.parent?.isHidden == false, !node.isHidden { sparks += 1 }
        }
        XCTAssertEqual(sparks, 14)
        XCTAssertGreaterThan(card?.simdPosition.y ?? 0, 0.5)
    }

    /// Les pièces que la scène déplace, montre ou cache ne reçoivent rien à la construction : une valeur posée là
    /// restait à l'image par-dessus celles de l'animation (la carte, cachée à la construction, ne se voyait jamais).
    func testTheMovingPartsAreLeftUntouchedUntilTheSceneRuns() {
        CardPack.table.pin(nil)
        let scene = Gallery.build(CardPack.id)
        var seen: [String: Int] = [:]
        scene.node.enumerateHierarchy { node, _ in
            guard let name = node.name, ["pack", "strip", "card", "spark"].contains(name) else { return }
            seen[name, default: 0] += 1
            XCTAssertFalse(node.isHidden, "\(name) n'est pas cachée à la construction")
            XCTAssertEqual(node.opacity, 1, "\(name) garde son opacité")
            XCTAssertEqual(node.simdPosition, SIMD3<Float>(0, 0, 0), "\(name) n'a pas de place")
            XCTAssertEqual(node.simdScale, SIMD3<Float>(1, 1, 1), "\(name) n'a pas de taille")
            XCTAssertEqual(node.simdTransform, matrix_identity_float4x4, "\(name) n'est pas tournée")
        }
        XCTAssertEqual(seen, ["pack": 1, "strip": 1, "card": 1, "spark": 14])
        // Le devant de la carte n'est imprimé que par la scène qui tourne.
        var fronts: [SCNMaterial] = []
        scene.node.enumerateHierarchy { node, _ in
            for skin in node.geometry?.materials ?? [] where skin.name == "face" { fronts.append(skin) }
        }
        XCTAssertEqual(fronts.count, 1)
        XCTAssertFalse(fronts.first?.diffuse.contents is UIImage, "pas d'image à la construction")
        // Dès la première image, tout est à sa place : la pochette au milieu, la carte et les étincelles cachées.
        scene.animate?(0)
        XCTAssertTrue(fronts.first?.diffuse.contents is UIImage, "la carte tirée est imprimée")
        scene.node.enumerateHierarchy { node, _ in
            switch node.name {
            case "pack": XCTAssertEqual(node.simdPosition.y, 0.5, accuracy: 0.26)
            case "card", "spark": XCTAssertTrue(node.isHidden)
            default: break
            }
        }
    }
}
