import Projection
import SceneKit
import UIKit
import simd

/// Le style d'un cadre photo.
enum FrameStyle: String, Codable, CaseIterable, Identifiable {
    /// Une baguette en bois et un passe-partout crème.
    case wood
    /// Un fin cadre noir, moderne.
    case thin
    /// Un tirage instantané : bord blanc large en bas, un peu de travers, tenu par un bout de ruban adhésif.
    case polaroid
    /// Un cadre doré mouluré.
    case gold
    /// Pas de cadre : la photo collée au mur par deux bandes de papier coloré.
    case washi

    var id: String { rawValue }

    var name: String {
        switch self {
        case .wood: return T("Bois", "Wood")
        case .thin: return T("Fin noir", "Thin black")
        case .polaroid: return T("Instantané", "Instant")
        case .gold: return T("Doré", "Gold")
        case .washi: return T("Papier collé", "Paper tape")
        }
    }

    /// Un symbole SF pour le représenter dans les listes.
    var symbol: String {
        switch self {
        case .wood: return "photo.artframe"
        case .thin: return "rectangle"
        case .polaroid: return "camera"
        case .gold: return "crown"
        case .washi: return "bandage"
        }
    }

    /// Le bois et le fin noir sont offerts ; les autres demandent « Pro ».
    var access: Access {
        switch self {
        case .wood, .thin: return .free
        case .polaroid, .gold, .washi: return .pro
        }
    }
}

/// Une photo encadrée, accrochée à un mur de la pièce.
///
/// Objet de mur (voir `RoomAnchors.transform`) : le dos à l'origine, y vers le haut, z qui sort du mur ; le cadre est
/// centré sur l'origine. La photo fait 0,30 de large (l'unité vaut le petit côté de la pièce) et sa hauteur suit ses
/// proportions, sans dépasser 0,42 : une photo très en hauteur est un peu moins large. Le cadre a une vraie épaisseur :
/// c'est en le voyant de côté, quand la tête bouge, qu'on comprend qu'il est accroché là.
///
/// La forme du cadre est celle de la première photo. Une photo qui la remplace (`image`, pour le diaporama) arrive en
/// fondu et remplit le cadre, quitte à être rognée.
final class PhotoFrame: Placeable {
    let node = SCNNode()
    let slot: Slot = .frames
    var placement: Placement?

    /// La photo. La changer lance un fondu enchaîné d'une seconde vers la nouvelle.
    var image: UIImage {
        didSet { if image !== oldValue { beginFade() } }
    }

    /// Le style. Le changer reconstruit le cadre.
    var style: FrameStyle {
        didSet { if style != oldValue { rebuild() } }
    }

    /// La durée du fondu entre deux photos, en secondes.
    static let fadeDuration: Float = 1.0
    /// La largeur de référence de la photo, en repère « unité ».
    static let width: Float = 0.30
    /// La hauteur à ne pas dépasser.
    static let tallest: Float = 0.42

    /// La taille de la photo dans le cadre.
    private let size: Vec2
    /// Tout le cadre : vidé et reconstruit quand le style change. C'est lui qui penche pour un tirage de travers.
    private let hanger = SCNNode()
    /// Les deux feuilles superposées : l'une montre la photo en place, l'autre fait arriver la suivante.
    private let sheets: [SCNNode]
    private let skins: [SCNMaterial]
    /// Laquelle des deux feuilles montre la photo en place.
    private var shown = 0
    /// Où est la photo dans le cadre.
    private var photoAt = Vec3(0, 0, 0.01)
    private var fading = false
    private var fade: Float = 0

    private var glass: SCNNode?
    private var glassSkin: SCNMaterial?
    /// Où est le reflet du verre (pour ne le déplacer que si la tête a bougé).
    private var glare = Vec2(9, 9)
    /// La dernière lumière appliquée à la photo.
    private var light: RoomLight?
    /// De la pièce vers le repère du cadre : pour savoir d'où on le regarde.
    private var toLocal: simd_float4x4 = matrix_identity_float4x4

    init(image: UIImage, style: FrameStyle) {
        self.image = image
        self.style = style
        let pixels: CGSize = image.size
        let ratio: Float = pixels.width > 0 ? Float(pixels.height / pixels.width) : 0.75
        let size: Vec2 = PhotoFrame.photoSize(ratio)
        self.size = size
        var nodes: [SCNNode] = []
        var materials: [SCNMaterial] = []
        for _ in 0..<2 {
            let skin = PhotoFrame.photoSkin()
            let plane = SCNPlane(width: CGFloat(size.x), height: CGFloat(size.y))
            plane.materials = [skin]
            nodes.append(SCNNode(geometry: plane))
            materials.append(skin)
        }
        sheets = nodes
        skins = materials
        node.addChildNode(hanger)
        PhotoFrame.fill(skins[0], with: image, into: size)
        sheets[1].isHidden = true
        rebuild()
    }

    /// La taille de la photo d'après ses proportions (`ratio` : hauteur sur largeur).
    static func photoSize(_ ratio: Float) -> Vec2 {
        let r: Float = max(0.4, min(2.4, ratio))
        var w: Float = PhotoFrame.width
        var h: Float = w * r
        if h > PhotoFrame.tallest {
            h = PhotoFrame.tallest
            w = h / r
        }
        return Vec2(w, h)
    }

    // MARK: RoomFeature

    func layout(_ anchors: RoomAnchors) {
        settle(anchors)
        toLocal = node.simdTransform.inverse
    }

    func update(_ frame: RoomFrame) {
        // Le fondu : la nouvelle photo apparaît par-dessus l'ancienne, qui reste entière dessous jusqu'au bout
        // (si elle s'effaçait en même temps, on verrait le fond du cadre au travers à mi-chemin).
        if fading {
            fade += frame.dt / PhotoFrame.fadeDuration
            if fade >= 1 {
                finishFade()
            } else {
                let k: Float = fade * fade * (3 - 2 * fade)
                sheets[1 - shown].opacity = CGFloat(k)
            }
        }
        // La photo suit la lumière de la pièce.
        if light != frame.light {
            light = frame.light
            apply(frame.light)
        }
        // Le reflet du verre glisse quand la tête bouge.
        if let glassSkin {
            let eye: SIMD4<Float> = toLocal * SIMD4<Float>(frame.eye.x, frame.eye.y, frame.eye.z, 1)
            let away: Float = max(0.05, eye.z)
            let sx: Float = atan2(eye.x, away) / (Float.pi / 2)
            let sy: Float = atan2(eye.y, away) / (Float.pi / 2)
            if abs(sx - glare.x) > 0.002 || abs(sy - glare.y) > 0.002 {
                glare = Vec2(sx, sy)
                var m = SCNMatrix4Identity
                m.m11 = 0.4
                m.m22 = 0.4
                m.m41 = -sx * 0.8
                m.m42 = sy * 0.5
                glassSkin.diffuse.contentsTransform = m
            }
        }
    }

    // MARK: Le fondu

    private func beginFade() {
        if fading { finishFade() }
        let next: Int = 1 - shown
        PhotoFrame.fill(skins[next], with: image, into: size)
        sheets[next].opacity = 0
        sheets[next].isHidden = false
        fade = 0
        fading = true
    }

    private func finishFade() {
        let next: Int = 1 - shown
        sheets[next].opacity = 1
        sheets[shown].isHidden = true
        // L'ancienne photo est relâchée.
        skins[shown].diffuse.contents = nil
        shown = next
        fading = false
        placeSheets()
    }

    /// La photo en place contre le fond du cadre ; l'autre feuille un cheveu devant, prête pour le prochain fondu.
    private func placeSheets() {
        sheets[shown].simdPosition = photoAt
        sheets[shown].renderingOrder = 0
        sheets[1 - shown].simdPosition = photoAt + Vec3(0, 0, 0.0015)
        sheets[1 - shown].renderingOrder = 1
    }

    // MARK: La lumière

    /// La photo n'est pas éclairée par les lampes (sur un mur de côté, elle serait illisible) : elle garde ses
    /// couleurs, baissées et teintées d'après la lumière de la pièce. La nuit, elle rougit avec le reste.
    private func apply(_ light: RoomLight) {
        let c: SIMD3<Float> = light.rgb
        let lowest: Float = min(c.x, min(c.y, c.z))
        // Une lumière ordinaire teinte à peine la photo ; une lumière très colorée (le rouge de la nuit) la teinte tout à fait.
        let wash: Float = max(0, min(1, (lowest - 0.2) / 0.44)) * 0.5
        let level: Float = max(0.2, min(1, 0.2 + 0.62 * light.brightness))
        let white = SIMD3<Float>(1, 1, 1)
        let tone: SIMD3<Float> = (c + (white - c) * wash) * level
        let color = UIColor(red: CGFloat(tone.x), green: CGFloat(tone.y), blue: CGFloat(tone.z), alpha: 1)
        for skin in skins { skin.multiply.contents = color }
        glass?.opacity = CGFloat(max(0, min(1, light.brightness)))
    }

    // MARK: Construire

    private func rebuild() {
        hanger.childNodes.forEach { $0.removeFromParentNode() }
        hanger.simdEulerAngles = Vec3(0, 0, 0)
        glass = nil
        glassSkin = nil
        glare = Vec2(9, 9)
        light = nil

        let w: Float = size.x
        let h: Float = size.y
        let signs: [Float] = [-1, 1]
        /// Les parties fixes du cadre, fondues en un seul objet à la fin.
        let solid = SCNNode()
        /// Ce qui tient ensemble : le cadre, la photo, le verre.
        let holder = SCNNode()
        /// Ce qui est collé au mur par-dessus : les rubans.
        var tapes: [SCNNode] = []
        /// L'encombrement du cadre, pour son ombre.
        var outer = Vec2(w, h)
        var photoY: Float = 0
        var photoZ: Float = 0.01
        var glassZ: Float?
        var glassSize = Vec2(w, h)
        // L'ombre : de combien elle déborde, de combien elle descend, sa force.
        var shadePad: Float = 0.03
        var shadeDrop: Float = 0.014
        var shadeStrength: CGFloat = 0.5

        switch style {
        case .wood:
            let mat: Float = 0.036
            let bar: Float = 0.03
            let inner = Vec2(w + 2 * mat, h + 2 * mat)
            // Le fond, sur lequel la photo est posée
            solid.addChildNode(Build.box(Vec3(inner.x, inner.y, 0.008), at: Vec3(0, 0, 0.012), material: PhotoFrame.backing))
            // Le passe-partout : quatre bandes de carton crème autour de la photo, un peu au-dessus d'elle
            PhotoFrame.addBars(to: solid, around: Vec2(w, h), width: mat, from: 0.016, to: 0.021, material: PhotoFrame.cream)
            // La baguette
            PhotoFrame.addBars(to: solid, around: inner, width: bar, from: 0, to: 0.04, material: PhotoFrame.wood, chamfer: 0.004)
            photoZ = 0.0172
            glassZ = 0.027
            glassSize = inner
            outer = Vec2(inner.x + 2 * bar, inner.y + 2 * bar)

        case .thin:
            let margin: Float = 0.016
            let bar: Float = 0.009
            let inner = Vec2(w + 2 * margin, h + 2 * margin)
            // Un fond blanc qui dépasse un peu autour de la photo
            solid.addChildNode(Build.box(Vec3(inner.x, inner.y, 0.006), at: Vec3(0, 0, 0.013), material: PhotoFrame.white))
            PhotoFrame.addBars(to: solid, around: inner, width: bar, from: 0, to: 0.032, material: PhotoFrame.black)
            photoZ = 0.0172
            glassZ = 0.024
            glassSize = inner
            outer = Vec2(inner.x + 2 * bar, inner.y + 2 * bar)

        case .gold:
            let lip: Float = 0.010
            let cove: Float = 0.022
            let rim: Float = 0.014
            solid.addChildNode(Build.box(Vec3(w, h, 0.006), at: Vec3(0, 0, 0.013), material: PhotoFrame.backing))
            // La moulure, de la photo vers l'extérieur : un filet clair, une gorge plus sombre, un bord haut.
            PhotoFrame.addBars(to: solid, around: Vec2(w, h), width: lip, from: 0, to: 0.034, material: PhotoFrame.goldPale)
            let second = Vec2(w + 2 * lip, h + 2 * lip)
            PhotoFrame.addBars(to: solid, around: second, width: cove, from: 0, to: 0.026, material: PhotoFrame.goldDeep)
            let third = Vec2(second.x + 2 * cove, second.y + 2 * cove)
            PhotoFrame.addBars(to: solid, around: third, width: rim, from: 0, to: 0.046, material: PhotoFrame.gold, chamfer: 0.004)
            // Une perle dans chaque coin de la gorge
            let bead = SCNSphere(radius: 0.011)
            bead.segmentCount = 12
            bead.materials = [PhotoFrame.goldPale]
            for sx in signs {
                for sy in signs {
                    let knob = SCNNode(geometry: bead)
                    knob.simdPosition = Vec3(sx * (w / 2 + lip + cove / 2), sy * (h / 2 + lip + cove / 2), 0.026)
                    knob.simdScale = Vec3(1, 1, 0.6)
                    solid.addChildNode(knob)
                }
            }
            photoZ = 0.0172
            glassZ = 0.022
            outer = Vec2(third.x + 2 * rim, third.y + 2 * rim)

        case .polaroid:
            let side: Float = 0.022
            let top: Float = 0.024
            let bottom: Float = 0.078
            let thick: Float = 0.006
            let card = Vec2(w + 2 * side, h + top + bottom)
            solid.addChildNode(PhotoFrame.block(Vec3(card.x, card.y, thick), at: Vec3(0, 0, 0.002 + thick / 2),
                                                material: PhotoFrame.paper, chamfer: 0.002))
            // La photo est en haut de la carte, au-dessus du grand bord blanc.
            photoY = (bottom - top) / 2
            photoZ = 0.002 + thick + 0.0012
            outer = card
            // De travers, et le bas qui se décolle un peu du mur : la carte pivote autour de son bord haut, là où le
            // ruban la tient.
            hanger.simdEulerAngles = Vec3(0, 0, -0.07)
            let pivot = Vec3(0, card.y / 2, 0)
            let lift = simd_float4x4(simd_quatf(angle: -0.045, axis: Vec3(1, 0, 0)))
            holder.simdTransform = PhotoFrame.translation(pivot) * lift * PhotoFrame.translation(-pivot)
            // Le bout de ruban adhésif, à cheval sur le haut de la carte et sur le mur
            let tape = Build.box(Vec3(0.085, 0.036, 0.0016), at: Vec3(0.004, card.y / 2 + 0.002, 0.002 + thick + 0.0025),
                                 material: PhotoFrame.tape)
            tape.simdEulerAngles = Vec3(0, 0, 0.1)
            tapes.append(tape)
            shadePad = 0.016
            shadeDrop = 0.01
            shadeStrength = 0.6

        case .washi:
            let edge: Float = 0.008
            let thick: Float = 0.004
            let sheet = Vec2(w + 2 * edge, h + 2 * edge)
            // Le tirage : un papier épais, avec un petit bord blanc
            solid.addChildNode(Build.box(Vec3(sheet.x, sheet.y, thick), at: Vec3(0, 0, 0.0015 + thick / 2), material: PhotoFrame.paper))
            photoZ = 0.0015 + thick + 0.0012
            outer = sheet
            // Posée à la main : pas tout à fait droite.
            hanger.simdEulerAngles = Vec3(0, 0, 0.035)
            // Les deux bandes de papier coloré, en travers des coins du haut
            let z: Float = photoZ + 0.004
            let left = Build.box(Vec3(0.11, 0.032, 0.0014), at: Vec3(-sheet.x / 2 + 0.012, sheet.y / 2 - 0.012, z),
                                 material: PhotoFrame.washiDots)
            left.simdEulerAngles = Vec3(0, 0, 0.72)
            tapes.append(left)
            let right = Build.box(Vec3(0.10, 0.032, 0.0014), at: Vec3(sheet.x / 2 - 0.012, sheet.y / 2 - 0.012, z),
                                  material: PhotoFrame.washiStripes)
            right.simdEulerAngles = Vec3(0, 0, -0.66)
            tapes.append(right)
            shadePad = 0.014
            shadeDrop = 0.008
            shadeStrength = 0.55
        }

        // L'ombre portée sur le mur : un plan sombre aux bords flous, juste derrière, décalé vers le bas.
        let shadePlane = SCNPlane(width: CGFloat(outer.x + 2 * shadePad), height: CGFloat(outer.y + 2 * shadePad))
        shadePlane.materials = [PhotoFrame.shadowSkin(shadeStrength)]
        let shade = SCNNode(geometry: shadePlane)
        shade.simdPosition = Vec3(0, -shadeDrop, 0.0012)
        hanger.addChildNode(shade)

        // Le cadre lui-même, en un seul objet
        holder.addChildNode(solid.flattenedClone())

        // La photo
        photoAt = Vec3(0, photoY, photoZ)
        for sheet in sheets {
            sheet.removeFromParentNode()
            holder.addChildNode(sheet)
        }
        placeSheets()

        // Le verre : on ne le voit que par son reflet.
        if let glassZ {
            let pane = SCNPlane(width: CGFloat(glassSize.x), height: CGFloat(glassSize.y))
            let skin = PhotoFrame.glassPane()
            pane.materials = [skin]
            let paneNode = SCNNode(geometry: pane)
            paneNode.simdPosition = Vec3(0, 0, glassZ)
            paneNode.renderingOrder = 2
            holder.addChildNode(paneNode)
            glass = paneNode
            glassSkin = skin
        }

        hanger.addChildNode(holder)
        for tape in tapes { hanger.addChildNode(tape) }
        // Un cadre de deux millimètres n'a rien à faire dans le calcul des ombres : la sienne est dessinée.
        hanger.enumerateHierarchy { child, _ in child.castsShadow = false }
    }

    /// Les quatre côtés d'un cadre autour d'une ouverture : `width` est leur largeur, ils vont de `back` à `front`
    /// en épaisseur. Ceux de gauche et de droite sont des barres couchées qu'on redresse : le fil du bois suit la baguette.
    private static func addBars(to parent: SCNNode, around opening: Vec2, width: Float, from back: Float, to front: Float,
                                material: SCNMaterial, chamfer: Float = 0) {
        let depth: Float = front - back
        let z: Float = (front + back) / 2
        let long: Float = opening.x + 2 * width
        let signs: [Float] = [-1, 1]
        for side in signs {
            let y: Float = side * (opening.y + width) / 2
            parent.addChildNode(PhotoFrame.block(Vec3(long, width, depth), at: Vec3(0, y, z), material: material, chamfer: chamfer))
        }
        for side in signs {
            let x: Float = side * (opening.x + width) / 2
            let bar = PhotoFrame.block(Vec3(opening.y, width, depth), at: Vec3(x, 0, z), material: material, chamfer: chamfer)
            bar.simdEulerAngles = Vec3(0, 0, Float.pi / 2)
            parent.addChildNode(bar)
        }
    }

    /// Une boîte de `Build.box`, aux arêtes adoucies en trois facettes seulement : à cette taille, dix ne se voient pas.
    private static func block(_ size: Vec3, at center: Vec3, material: SCNMaterial, chamfer: Float) -> SCNNode {
        let node = Build.box(size, at: center, material: material, chamfer: chamfer)
        if chamfer > 0, let box = node.geometry as? SCNBox { box.chamferSegmentCount = 3 }
        return node
    }

    private static func translation(_ t: Vec3) -> simd_float4x4 {
        var m: simd_float4x4 = matrix_identity_float4x4
        m.columns.3 = SIMD4<Float>(t.x, t.y, t.z, 1)
        return m
    }

    // MARK: Les matières

    /// La matière d'une feuille de photo : ses propres couleurs, sans les lampes (voir `apply`).
    private static func photoSkin() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.locksAmbientWithDiffuse = false
        m.ambient.contents = UIColor.black
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 8
        return m
    }

    /// Pose une photo sur une feuille : elle remplit l'ouverture du cadre, rognée au centre si ses proportions diffèrent.
    private static func fill(_ skin: SCNMaterial, with image: UIImage, into size: Vec2) {
        skin.diffuse.contents = image
        let iw = Float(image.size.width)
        let ih = Float(image.size.height)
        var m = SCNMatrix4Identity
        if iw > 0, ih > 0, size.x > 0, size.y > 0 {
            let photo: Float = iw / ih
            let hole: Float = size.x / size.y
            if photo > hole {
                // Photo plus large que le cadre : on n'en montre que le milieu, dans la largeur.
                let s: Float = hole / photo
                m.m11 = s
                m.m41 = (1 - s) / 2
            } else {
                let s: Float = photo / hole
                m.m22 = s
                m.m42 = (1 - s) / 2
            }
        }
        skin.diffuse.contentsTransform = m
    }

    /// Le verre : transparent, sauf un reflet très léger qui se promène (voir `update`).
    private static func glassPane() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.locksAmbientWithDiffuse = false
        m.ambient.contents = UIColor.black
        m.diffuse.contents = PhotoFrame.glareImage
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.diffuse.mipFilter = .linear
        m.transparency = 0.3
        m.writesToDepthBuffer = false
        return m
    }

    private static func shadowSkin(_ strength: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.locksAmbientWithDiffuse = false
        m.ambient.contents = UIColor.black
        m.diffuse.contents = PhotoFrame.shadowImage
        m.transparency = strength
        m.writesToDepthBuffer = false
        return m
    }

    // Les matières des cadres ne changent jamais : tous les cadres se les partagent.
    private static let wood: SCNMaterial = Paint.image(PhotoFrame.woodImage)
    private static let cream: SCNMaterial = Paint.matte(UIColor(hex: 0xF1E9D6))
    private static let backing: SCNMaterial = Paint.matte(UIColor(hex: 0x2B2622))
    private static let white: SCNMaterial = Paint.matte(UIColor(hex: 0xF7F5F0))
    private static let black: SCNMaterial = Paint.gloss(UIColor(hex: 0x17181A), shine: 0.35)
    private static let gold: SCNMaterial = Paint.gloss(UIColor(hex: 0xC8A04A), shine: 0.9)
    private static let goldDeep: SCNMaterial = Paint.gloss(UIColor(hex: 0x9C7A30), shine: 0.6)
    private static let goldPale: SCNMaterial = Paint.gloss(UIColor(hex: 0xE2C673), shine: 0.9)
    private static let paper: SCNMaterial = Paint.matte(UIColor(hex: 0xF4F1EA))
    private static let tape: SCNMaterial = Paint.matte(UIColor(hex: 0xE6D9B0))
    private static let washiDots: SCNMaterial = Paint.image(PhotoFrame.dotsImage)
    private static let washiStripes: SCNMaterial = Paint.image(PhotoFrame.stripesImage)

    // MARK: Les images (dessinées une fois pour toutes)

    /// Le bois d'une baguette : le fil court dans la longueur de l'image.
    private static let woodImage: UIImage = Paint.draw(width: 256, height: 64) { c, size in
        c.setFillColor(UIColor(hex: 0x8B5E3C).cgColor)
        c.fill(CGRect(origin: .zero, size: size))
        var seed: UInt64 = 41
        func random() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) % 10_000) / 10_000
        }
        for _ in 0..<40 {
            let y: CGFloat = random() * size.height
            let alpha: CGFloat = 0.08 + random() * 0.16
            let drift: CGFloat = (random() - 0.5) * 5
            c.setStrokeColor(UIColor(red: 0.30, green: 0.18, blue: 0.09, alpha: alpha).cgColor)
            c.setLineWidth(0.6 + random() * 1.6)
            c.move(to: CGPoint(x: 0, y: y))
            c.addLine(to: CGPoint(x: size.width, y: y + drift))
            c.strokePath()
        }
        // Un filet plus clair le long d'un bord : l'arête de la baguette
        c.setFillColor(UIColor(white: 1, alpha: 0.10).cgColor)
        c.fill(CGRect(x: 0, y: 0, width: size.width, height: 6))
    }

    /// Une bande de papier corail à pois blancs.
    private static let dotsImage: UIImage = Paint.draw(width: 128, height: 32) { c, size in
        c.setFillColor(UIColor(hex: 0xF0907E).cgColor)
        c.fill(CGRect(origin: .zero, size: size))
        c.setFillColor(UIColor(white: 1, alpha: 0.85).cgColor)
        for column in 0..<8 {
            for row in 0..<2 {
                let x: CGFloat = 8 + CGFloat(column) * 16 + (row == 0 ? 0 : 8)
                let y: CGFloat = 8 + CGFloat(row) * 16
                c.fillEllipse(in: CGRect(x: x - 3, y: y - 3, width: 6, height: 6))
            }
        }
    }

    /// Une bande de papier vert d'eau à rayures en biais.
    private static let stripesImage: UIImage = Paint.draw(width: 128, height: 32) { c, size in
        c.setFillColor(UIColor(hex: 0x7CC8B4).cgColor)
        c.fill(CGRect(origin: .zero, size: size))
        c.setStrokeColor(UIColor(white: 1, alpha: 0.7).cgColor)
        c.setLineWidth(4)
        for i in 0..<12 {
            let x: CGFloat = CGFloat(i) * 14 - 20
            c.move(to: CGPoint(x: x, y: size.height + 2))
            c.addLine(to: CGPoint(x: x + size.height + 4, y: -2))
        }
        c.strokePath()
    }

    /// Le reflet du verre : une large bande claire et un filet, en biais, qui se répètent sans raccord quand l'image
    /// glisse (le motif ne dépend que de u + v, et il revient au bout d'une image).
    private static let glareImage: UIImage = Paint.draw(width: 256, height: 256, opaque: false) { c, size in
        var colors: [CGColor] = []
        var stops: [CGFloat] = []
        // Une période du motif : (où, force)
        let period: [(CGFloat, CGFloat)] = [(0, 0), (0.35, 0.5), (0.55, 0), (0.68, 0), (0.74, 0.3), (0.80, 0)]
        for turn in 0..<2 {
            for (at, alpha) in period {
                colors.append(UIColor(red: 1, green: 1, blue: 1, alpha: alpha).cgColor)
                stops.append((at + CGFloat(turn)) / 2)
            }
        }
        colors.append(UIColor(red: 1, green: 1, blue: 1, alpha: 0).cgColor)
        stops.append(1)
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: stops) else { return }
        c.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: size.width, y: size.height), options: [])
    }

    /// L'ombre : du bord (transparent) vers le cœur (sombre), en seize couches d'un pixel. Un flou dessiné.
    private static let shadowImage: UIImage = Paint.draw(width: 128, height: 128, opaque: false) { c, size in
        c.setFillColor(UIColor(white: 0, alpha: 0.11).cgColor)
        for layer in 0..<16 {
            let inset = CGFloat(layer)
            let radius = CGFloat(16 - layer)
            let rect = CGRect(x: inset, y: inset, width: size.width - 2 * inset, height: size.height - 2 * inset)
            c.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            c.fillPath()
        }
    }
}
