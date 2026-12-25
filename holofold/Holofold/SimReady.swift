import SceneKit
import UIKit
import simd

// MARK: - Les objets de NVIDIA SimReady
//
// Dix objets du jeu de données « SimReady » de NVIDIA (licence CC BY 4.0) sont embarqués dans l'app, chacun dans
// un fichier compact « .simr » écrit par les outils de `tools/simready` : rien n'est téléchargé. Ces outils les
// allègent (moins de triangles, images plus petites) et effacent du réveil deux marques déposées.
//
// Dans le fichier, l'objet est posé sur y = 0, centré sur son axe, de face vers +z ; il n'est pas plus haut que 1
// ni plus large que 0,42 de rayon. Ses images : la couleur, les normales, et une image de réglages dont le canal
// rouge est l'occlusion, le vert la rugosité et le bleu le métal.

/// Un objet tel qu'il est écrit dans son fichier « .simr ».
struct SimModel {
    /// Une matière.
    struct Paint: Equatable {
        /// La teinte (rouge, vert, bleu, de 0 à 1, tels qu'on les voit à l'écran) et l'opacité.
        var tint: SIMD4<Float>
        var roughness: Float
        var metalness: Float
        /// La lumière propre de la matière.
        var glow: SIMD3<Float>
        /// Les rangs de ses images dans le fichier.
        var color: Int?
        var normal: Int?
        var settings: Int?
        /// Du verre ou un plastique translucide.
        var glass: Bool
        /// La rugosité, le métal et l'occlusion sont-ils lus dans l'image de réglages ?
        var roughMap: Bool
        var metalMap: Bool
        var occlusionMap: Bool
    }

    /// Des triangles d'une seule matière.
    struct Piece {
        var paint: Int
        var vertexCount: Int
        var triangleCount: Int
        /// Par sommet : la place (3 réels), la normale (3), la tangente et son signe (4), la coordonnée de
        /// texture (2, l'origine en haut à gauche de l'image comme l'attend SceneKit).
        var positions: Data
        var normals: Data
        var tangents: Data
        var coords: Data
        var indices: Data
        var bytesPerIndex: Int
    }

    static let version = 1
    /// Le plus grand rayon permis autour de l'axe, en hauteurs d'objet (celui des modèles importés).
    static let widest: Float = 0.42

    /// Le plus grand rayon de l'objet autour de son axe et sa hauteur, dans les unités du fichier.
    var radius: Float = 0
    var height: Float = 0
    /// La hauteur du vrai objet, en mètres.
    var realHeight: Float = 0
    var images: [Data] = []
    var paints: [Paint] = []
    var pieces: [Piece] = []

    var triangleCount: Int { pieces.reduce(0) { $0 + $1.triangleCount } }
    var vertexCount: Int { pieces.reduce(0) { $0 + $1.vertexCount } }

    // MARK: Lecture

    /// Lit un fichier « .simr ». Rien n'est supposé : chaque longueur est vérifiée, et un fichier tronqué ou
    /// incohérent est refusé en entier.
    init?(data: Data) {
        var file = SimReader(data)
        guard file.bytes(4) == Data("SIMR".utf8), file.count() == SimModel.version,
              let imageCount = file.count(), let paintCount = file.count(), let pieceCount = file.count(), file.count() != nil,
              let radius = file.float(), let height = file.float(), let realHeight = file.float(), file.float() != nil,
              imageCount <= 64, (1...64).contains(paintCount), (1...64).contains(pieceCount),
              radius > 0, radius <= SimModel.widest + 0.001, height > 0, height <= 1.001, realHeight > 0 else { return nil }
        self.radius = radius
        self.height = height
        self.realHeight = realHeight

        for _ in 0..<imageCount {
            guard let width = file.count(), let tall = file.count(), let length = file.count(),
                  (1...8192).contains(width), (1...8192).contains(tall), length > 0,
                  let blob = file.bytes(length), file.align() else { return nil }
            images.append(blob)
        }

        for _ in 0..<paintCount {
            guard let tint = file.bytes(4), let roughness = file.float(), let metalness = file.float(), let glow = file.bytes(4),
                  let color = file.signed(), let normal = file.signed(), let settings = file.signed(), let flags = file.count(),
                  roughness >= 0, roughness <= 1, metalness >= 0, metalness <= 1 else { return nil }
            // -1 : pas d'image. Tout autre rang doit être celui d'une image du fichier.
            guard [color, normal, settings].allSatisfy({ $0 == -1 || (0..<imageCount).contains($0) }) else { return nil }
            let colorImage: Int? = color == -1 ? nil : color
            let normalImage: Int? = normal == -1 ? nil : normal
            let settingsImage: Int? = settings == -1 ? nil : settings
            let t = [UInt8](tint), g = [UInt8](glow)
            let needsSettings = flags & (SimModel.roughMapFlag | SimModel.metalMapFlag | SimModel.occlusionMapFlag) != 0
            if needsSettings, settingsImage == nil { return nil }
            paints.append(Paint(tint: SIMD4<Float>(Float(t[0]), Float(t[1]), Float(t[2]), Float(t[3])) / 255,
                                roughness: roughness, metalness: metalness,
                                glow: SIMD3<Float>(Float(g[0]), Float(g[1]), Float(g[2])) / 255,
                                color: colorImage, normal: normalImage, settings: settingsImage,
                                glass: flags & SimModel.glassFlag != 0, roughMap: flags & SimModel.roughMapFlag != 0,
                                metalMap: flags & SimModel.metalMapFlag != 0, occlusionMap: flags & SimModel.occlusionMapFlag != 0))
        }

        for _ in 0..<pieceCount {
            guard let paint = file.count(), let vertices = file.count(), let indexCount = file.count(), let width = file.count(),
                  let box = file.floats(6), let frame = file.floats(4),
                  paint < paintCount, (3...2_000_000).contains(vertices), indexCount >= 3, indexCount % 3 == 0, indexCount <= 6_000_000,
                  width == 2 || width == 4, width == 4 || vertices <= 65536,
                  box.allSatisfy({ $0.isFinite }), frame.allSatisfy({ $0.isFinite }),
                  let places = file.bytes(vertices * 6), file.align(),
                  let directions = file.bytes(vertices * 4), file.align(),
                  let leanings = file.bytes(vertices * 4), file.align(),
                  let marks = file.bytes(vertices * 4), file.align(),
                  let indices = file.bytes(indexCount * width), file.align() else { return nil }
            // Aucun triangle ne désigne un sommet qui n'existe pas.
            let highest = indices.withUnsafeBytes { raw -> Int in
                var most = 0
                for index in 0..<indexCount {
                    let value = width == 2
                        ? Int(UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: index * 2, as: UInt16.self)))
                        : Int(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: index * 4, as: UInt32.self)))
                    if value > most { most = value }
                }
                return most
            }
            guard highest < vertices else { return nil }

            let origin = SIMD3<Float>(box[0], box[1], box[2]), span = SIMD3<Float>(box[3], box[4], box[5])
            var positions = [Float](repeating: 0, count: vertices * 3)
            var normals = [Float](repeating: 0, count: vertices * 3)
            var tangents = [Float](repeating: 0, count: vertices * 4)
            var coords = [Float](repeating: 0, count: vertices * 2)
            places.withUnsafeBytes { raw in
                for v in 0..<vertices {
                    for axis in 0..<3 {
                        let q = UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: (v * 3 + axis) * 2, as: UInt16.self))
                        positions[v * 3 + axis] = origin[axis] + span[axis] * Float(q) / 65535
                    }
                }
            }
            directions.withUnsafeBytes { raw in
                for v in 0..<vertices {
                    let x = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: v * 4, as: Int16.self))
                    let y = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: v * 4 + 2, as: Int16.self))
                    let n = SimModel.direction(Float(x) / 32767, Float(y) / 32767)
                    normals[v * 3] = n.x
                    normals[v * 3 + 1] = n.y
                    normals[v * 3 + 2] = n.z
                }
            }
            leanings.withUnsafeBytes { raw in
                for v in 0..<vertices {
                    let x = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: v * 4, as: Int16.self))
                    let y = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: v * 4 + 2, as: Int16.self))
                    let t = SimModel.direction(Float(x) / 32767, Float(y) / 32767)
                    tangents[v * 4] = t.x
                    tangents[v * 4 + 1] = t.y
                    tangents[v * 4 + 2] = t.z
                    // Le signe de la tangente est rangé dans le bit de poids faible de son premier nombre.
                    tangents[v * 4 + 3] = x & 1 == 1 ? 1 : -1
                }
            }
            marks.withUnsafeBytes { raw in
                for v in 0..<vertices {
                    let s = UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: v * 4, as: UInt16.self))
                    let t = UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: v * 4 + 2, as: UInt16.self))
                    coords[v * 2] = frame[0] + frame[2] * Float(s) / 65535
                    // Le fichier compte v vers le haut de l'image, SceneKit vers le bas.
                    coords[v * 2 + 1] = 1 - (frame[1] + frame[3] * Float(t) / 65535)
                }
            }
            pieces.append(Piece(paint: paint, vertexCount: vertices, triangleCount: indexCount / 3,
                                positions: SimModel.block(positions), normals: SimModel.block(normals),
                                tangents: SimModel.block(tangents), coords: SimModel.block(coords),
                                indices: indices, bytesPerIndex: width))
        }
        guard file.atEnd else { return nil }
    }

    static let glassFlag = 1
    static let roughMapFlag = 2
    static let metalMapFlag = 4
    static let occlusionMapFlag = 8

    /// Une direction rangée sur deux nombres entre -1 et 1 (un octaèdre déplié).
    static func direction(_ x: Float, _ y: Float) -> SIMD3<Float> {
        let z = 1 - abs(x) - abs(y)
        let fold = max(-z, 0)
        let v = SIMD3<Float>(x + (x >= 0 ? -fold : fold), y + (y >= 0 ? -fold : fold), z)
        let length = simd_length(v)
        return length > 0 ? v / length : SIMD3<Float>(0, 0, 1)
    }

    private static func block(_ values: [Float]) -> Data {
        values.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    // MARK: Dans la scène

    /// L'objet prêt à être montré : un nœud par morceau, avec ses matières.
    func node() -> SCNNode {
        let pictures = images.map { UIImage(data: $0) }
        let skins = paints.map { SimModel.skin($0, pictures: pictures) }
        let holder = SCNNode()
        for piece in pieces {
            let count = piece.vertexCount
            let sources = [
                SCNGeometrySource(data: piece.positions, semantic: .vertex, vectorCount: count, usesFloatComponents: true,
                                  componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12),
                SCNGeometrySource(data: piece.normals, semantic: .normal, vectorCount: count, usesFloatComponents: true,
                                  componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12),
                SCNGeometrySource(data: piece.tangents, semantic: .tangent, vectorCount: count, usesFloatComponents: true,
                                  componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16),
                SCNGeometrySource(data: piece.coords, semantic: .texcoord, vectorCount: count, usesFloatComponents: true,
                                  componentsPerVector: 2, bytesPerComponent: 4, dataOffset: 0, dataStride: 8),
            ]
            let element = SCNGeometryElement(data: piece.indices, primitiveType: .triangles, primitiveCount: piece.triangleCount,
                                             bytesPerIndex: piece.bytesPerIndex)
            let geometry = SCNGeometry(sources: sources, elements: [element])
            geometry.materials = [skins[piece.paint]]
            let child = SCNNode(geometry: geometry)
            // Le verre est dessiné après le reste de l'objet, qu'il laisse voir. Sa transparence est réglée sur le
            // nœud : réglée sur la matière (`transparency`), elle n'était pas prise en compte et le verre restait
            // opaque sur les captures, quel que soit le mode.
            let paint = paints[piece.paint]
            if paint.glass {
                child.renderingOrder = 1
                child.opacity = CGFloat(SimModel.opacity(paint, pictured: skins[piece.paint].diffuse.contents is UIImage))
                #if DEBUG
                // « -simglass hide » : sans le verre, pour voir ce qu'il y a derrière lui.
                if UserDefaults.standard.string(forKey: "simglass") == "hide" { child.isHidden = true }
                #endif
            }
            holder.addChildNode(child)
        }
        return holder
    }

    /// La matière de SceneKit pour une matière du fichier.
    static func skin(_ paint: Paint, pictures: [UIImage?]) -> SCNMaterial {
        func picture(_ index: Int?) -> UIImage? {
            guard let index, pictures.indices.contains(index) else { return nil }
            return pictures[index]
        }
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        let tint = UIColor(red: CGFloat(paint.tint.x), green: CGFloat(paint.tint.y), blue: CGFloat(paint.tint.z), alpha: 1)
        m.diffuse.contents = picture(paint.color) ?? tint
        if let bumps = picture(paint.normal) { m.normal.contents = bumps }
        let settings = picture(paint.settings)
        if paint.roughMap, let settings {
            m.roughness.contents = settings
            m.roughness.textureComponents = .green
        } else {
            m.roughness.contents = NSNumber(value: paint.roughMap ? 0.5 : paint.roughness)
        }
        if paint.metalMap, let settings {
            m.metalness.contents = settings
            m.metalness.textureComponents = .blue
        } else {
            m.metalness.contents = NSNumber(value: paint.metalMap ? 0 : paint.metalness)
        }
        if paint.occlusionMap, let settings {
            m.ambientOcclusion.contents = settings
            m.ambientOcclusion.textureComponents = .red
        }
        if paint.glow.x + paint.glow.y + paint.glow.z > 0 {
            m.emission.contents = UIColor(red: CGFloat(paint.glow.x), green: CGFloat(paint.glow.y), blue: CGFloat(paint.glow.z), alpha: 1)
        }
        for property in [m.diffuse, m.normal, m.roughness, m.metalness, m.ambientOcclusion] {
            property.wrapS = .repeat
            property.wrapT = .repeat
            property.mipFilter = .linear
            property.maxAnisotropy = 4
        }
        // Dans le jeu de données, tous les maillages de ces objets sont déclarés visibles des deux côtés (une pale
        // de ventilateur, un abat-jour n'ont pas d'épaisseur).
        m.isDoubleSided = true
        if paint.glass {
            // Du verre : on voit à travers. Sa transparence est celle de son nœud (voir `node` et `opacity`) ;
            // la matière, elle, n'écrit pas dans le tampon de profondeur.
            if !(m.diffuse.contents is UIImage) {
                // Du verre clair : il ne renvoie pas de lumière diffuse, sinon il voilerait de blanc ce qui est
                // derrière lui (le cadran du réveil). Il assombrit à peine et il reflète.
                m.diffuse.contents = UIColor.black
                #if DEBUG
                // « -simglass white » : avec sa teinte, pour comparer sur les captures.
                if UserDefaults.standard.string(forKey: "simglass") == "white" { m.diffuse.contents = tint }
                #endif
            }
            m.writesToDepthBuffer = false
        }
        return m
    }

    /// L'opacité la plus forte d'un verre clair, et la plus faible d'une matière translucide qui a sa couleur
    /// (les pales du ventilateur). Ce sont des valeurs choisies, pas des valeurs du fichier.
    static let clearGlass: Float = 0.2
    static let tintedGlass: Float = 0.7

    /// L'opacité du morceau qui porte cette matière : 1, sauf pour le verre. `pictured` : elle a son image de
    /// couleur.
    static func opacity(_ paint: Paint, pictured: Bool) -> Float {
        guard paint.glass else { return 1 }
        return pictured ? max(paint.tint.w, tintedGlass) : min(paint.tint.w, clearGlass)
    }
}

/// Lit des nombres petit-boutistes dans un bloc d'octets, sans jamais dépasser la fin.
private struct SimReader {
    private let data: Data
    private var at: Int

    init(_ data: Data) {
        self.data = data
        at = data.startIndex
    }

    var atEnd: Bool { at == data.endIndex }

    mutating func bytes(_ count: Int) -> Data? {
        guard count >= 0, count <= data.endIndex - at else { return nil }
        defer { at += count }
        return data.subdata(in: at..<(at + count))
    }

    /// Avance jusqu'au prochain multiple de quatre octets depuis le début du fichier.
    mutating func align() -> Bool {
        let spare = (4 - (at - data.startIndex) % 4) % 4
        return bytes(spare) != nil
    }

    private mutating func raw() -> UInt32? {
        guard let four = bytes(4) else { return nil }
        return four.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self)) }
    }

    mutating func count() -> Int? { raw().map { Int($0) } }

    mutating func signed() -> Int? { raw().map { Int(Int32(bitPattern: $0)) } }

    mutating func float() -> Float? { raw().map { Float(bitPattern: $0) } }

    mutating func floats(_ count: Int) -> [Float]? {
        var values: [Float] = []
        for _ in 0..<count {
            guard let value = float() else { return nil }
            values.append(value)
        }
        return values
    }
}

// MARK: - Dans la galerie

enum SimReady {
    struct Item: Equatable {
        let id: String
        let symbol: String
        let french: String
        let english: String
    }

    /// Le crédit dû à l'auteur des modèles (la licence CC BY 4.0 le demande), montré sous l'objet et dans les
    /// réglages.
    static let credit = "NVIDIA SimReady · CC BY 4.0"
    static let source = "https://huggingface.co/datasets/nvidia/simready-assets"
    static let license = "https://creativecommons.org/licenses/by/4.0/"

    /// Les objets embarqués. L'identifiant est aussi le nom du fichier.
    static let items: [Item] = [
        Item(id: "simfan", symbol: "fan.desk.fill", french: "Ventilateur ancien", english: "Vintage fan"),
        Item(id: "simclock", symbol: "alarm.fill", french: "Réveil ancien", english: "Vintage alarm clock"),
        Item(id: "simlamp", symbol: "lamp.table.fill", french: "Lampe de table", english: "Table lamp"),
        Item(id: "simscale", symbol: "scalemass.fill", french: "Balance ancienne", english: "Vintage scale"),
        Item(id: "simguitar", symbol: "guitars.fill", french: "Guitare", english: "Guitar"),
        Item(id: "simphones", symbol: "headphones", french: "Casque audio", english: "Headphones"),
        Item(id: "simteapot", symbol: "cup.and.saucer.fill", french: "Théière", english: "Teapot"),
        Item(id: "simfrog", symbol: "leaf.fill", french: "Grenouille de bronze", english: "Bronze frog"),
        Item(id: "simlion", symbol: "crown.fill", french: "Lion de bronze", english: "Bronze lion"),
        Item(id: "simpixiu", symbol: "seal.fill", french: "Pixiu de jade", english: "Jade pixiu"),
    ]

    static func isOne(_ id: String) -> Bool { items.contains { $0.id == id } }

    private static let lock = NSLock()
    private static var last: (id: String, model: SimModel)?

    /// Le modèle d'un objet, lu dans les ressources de l'app. Seul le dernier lu est gardé : chacun pèse
    /// quelques mégaoctets.
    static func model(_ id: String) -> SimModel? {
        lock.lock()
        defer { lock.unlock() }
        if let last, last.id == id { return last.model }
        guard isOne(id), let url = Bundle.main.url(forResource: id, withExtension: "simr"),
              let data = try? Data(contentsOf: url), let model = SimModel(data: data) else { return nil }
        last = (id: id, model: model)
        return model
    }

    /// La puissance des deux lampes de l'objet, s'il mesurait un mètre de haut : celle de devant, celle de derrière.
    /// Elles ne font qu'adoucir les ombres : à 60 et 30, les objets clairs (la théière, le ventilateur) étaient
    /// brûlés et le casque noir devenait gris ; à 7 et 3,5, le flanc de la théière l'était encore.
    static let lampUnits: (front: Float, back: Float) = (3, 1.5)

    #if DEBUG
    /// Pour régler l'éclairage sur les captures : « -simlight 2 » double la puissance des deux lampes.
    static let lampScale: Float = UserDefaults.standard.string(forKey: "simlight").flatMap { Float($0) } ?? 1
    #else
    static let lampScale: Float = 1
    #endif

    /// L'objet exposé : le modèle sur son axe, et deux lampes douces qui tournent avec lui.
    static func exhibit(_ id: String) -> Exhibit? {
        guard let model = SimReady.model(id) else { return nil }
        let e = Exhibit()
        e.accent = UIColor(hex: 0xFFE9C8)
        // Un objet bas a son milieu plus bas : dans le coin, il est posé plus près de la charnière.
        e.middle = model.height * Layout.cornerPivot
        e.spread = max(Exhibit.footprint, model.radius + 0.06)
        e.reach = max(0.5, model.radius + 0.04)
        let body = model.node()
        body.enumerateHierarchy { child, _ in child.categoryBitMask = 1 | Dinosaur.lampCategory }
        e.node.addChildNode(body)

        // Elles n'éclairent que lui : en tournant, elles passeraient sinon tout près du mur.
        let spots: [(place: SIMD3<Float>, unit: Float)] = [
            (SIMD3<Float>(0.5, 1.2, 1.4), lampUnits.front * lampScale), (SIMD3<Float>(-0.6, 0.9, -1.3), lampUnits.back * lampScale),
        ]
        var lit: [(lamp: SCNLight, unit: Float)] = []
        for spot in spots {
            let lamp = SCNLight()
            lamp.type = .omni
            lamp.color = UIColor(hex: 0xFFF4E0)
            lamp.categoryBitMask = Dinosaur.lampCategory
            let holder = SCNNode()
            holder.light = lamp
            holder.simdPosition = spot.place
            body.addChildNode(holder)
            lit.append((lamp: lamp, unit: spot.unit))
        }
        let lamps = lit
        e.animate = { [unowned e] _ in
            for entry in lamps { e.power(entry.lamp, entry.unit) }
        }
        return e
    }
}
