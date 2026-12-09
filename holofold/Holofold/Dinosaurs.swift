import SceneKit
import UIKit
import simd

// MARK: - Les dinosaures animés
//
// Deux modèles libres de droits (CC0, de Quaternius) sont embarqués, chacun dans un fichier compact « .dino » :
// le maillage dans sa pose de repos, le poids de chaque os sur chaque sommet, et, pour chaque animation, la place
// de chaque os à chaque image (24 par seconde). Rien n'est simulé : c'est l'animation de l'auteur, rejouée os par
// os, et SceneKit déforme le maillage (`SCNSkinner`).
//
// Dans le fichier, l'animal a les pattes sur y = 0, la tête vers +z, et son plus grand rayon autour de l'axe du
// plateau, toutes poses confondues, vaut 1.

/// Un dinosaure tel qu'il est écrit dans son fichier.
struct DinoModel {
    struct Paint: Equatable {
        /// La couleur de la matière, 0xRRGGBB.
        var hex: UInt32
        /// Les triangles de cette matière : le premier, et combien.
        var first: Int
        var count: Int
    }

    /// Un repère sonore dans une animation. `kind` : 0 la voix de l'animal, 1 un choc au sol.
    struct Cue: Equatable {
        static let voice = 0
        static let thud = 1
        var time: Float
        var kind: Int
    }

    struct Clip {
        var name: String
        var frames: Int
        var cues: [Cue]
        /// Par image puis par os, dix nombres : la place (3), l'orientation (x, y, z, w) et l'échelle (3) de l'os
        /// dans le repère de l'animal.
        var poses: [Float]
    }

    /// La place d'un os à un instant.
    struct Pose {
        var place: SIMD3<Float>
        var turn: simd_quatf
        var scale: SIMD3<Float>

        var matrix: simd_float4x4 {
            var m = simd_float4x4(turn)
            m.columns.0 *= scale.x
            m.columns.1 *= scale.y
            m.columns.2 *= scale.z
            m.columns.3 = SIMD4<Float>(place.x, place.y, place.z, 1)
            return m
        }

        /// Entre deux poses : `share` vaut 0 pour celle-ci, 1 pour l'autre.
        func mixed(with other: Pose, _ share: Float) -> Pose {
            Pose(place: place + (other.place - place) * share,
                 turn: simd_slerp(turn, other.turn, share),
                 scale: scale + (other.scale - scale) * share)
        }
    }

    var vertexCount = 0
    var triangleCount = 0
    var boneCount = 0
    var framesPerSecond: Float = 24
    /// La hauteur au repos, puis le point le plus bas et le plus haut atteints pendant les animations.
    var height: Float = 0
    var low: Float = 0
    var high: Float = 0
    var paints: [Paint] = []
    var positions = Data()
    var normals = Data()
    var joints = Data()
    var weights = Data()
    var indices = Data()
    var inverseBind: [simd_float4x4] = []
    var clips: [Clip] = []

    // MARK: Lecture

    /// Lit un fichier « .dino ». Rien n'est supposé : chaque longueur est vérifiée, et un fichier tronqué ou
    /// incohérent est refusé en entier.
    init?(data: Data) {
        var file = Reader(data)
        guard file.bytes(4) == Data("DINO".utf8), file.count() == 1,
              let vertices = file.count(), let triangles = file.count(), let bones = file.count(),
              let materials = file.count(), let clipCount = file.count(),
              let fps = file.float(), let height = file.float(), let low = file.float(), let high = file.float(),
              (1...65535).contains(vertices), (1...200_000).contains(triangles), (1...255).contains(bones),
              (1...64).contains(materials), (1...32).contains(clipCount), fps > 0 else { return nil }
        vertexCount = vertices
        triangleCount = triangles
        boneCount = bones
        framesPerSecond = fps
        self.height = height
        self.low = low
        self.high = high
        for _ in 0..<materials {
            guard let color = file.bytes(4), let first = file.count(), let count = file.count(),
                  count > 0, first + count <= triangles else { return nil }
            let c = [UInt8](color)
            paints.append(Paint(hex: UInt32(c[0]) << 16 | UInt32(c[1]) << 8 | UInt32(c[2]), first: first, count: count))
        }
        guard let positions = file.bytes(vertices * 12), let normals = file.bytes(vertices * 12),
              let joints = file.bytes(vertices * 8), let weights = file.bytes(vertices * 16),
              let indices = file.bytes(triangles * 6) else { return nil }
        if (triangles * 3) % 2 == 1, file.bytes(2) == nil { return nil }
        self.positions = positions
        self.normals = normals
        self.joints = joints
        self.weights = weights
        self.indices = indices
        // Aucun sommet ne doit nommer un os qui n'existe pas, aucun triangle un sommet qui n'existe pas.
        guard Reader.words(joints).allSatisfy({ Int($0) < bones }),
              Reader.words(indices).allSatisfy({ Int($0) < vertices }) else { return nil }
        guard let inverse = file.floats(bones * 16) else { return nil }
        inverseBind = (0..<bones).map { b in
            let m = Array(inverse[(b * 16)..<(b * 16 + 16)])
            return simd_float4x4(columns: (SIMD4<Float>(m[0], m[1], m[2], m[3]), SIMD4<Float>(m[4], m[5], m[6], m[7]),
                                           SIMD4<Float>(m[8], m[9], m[10], m[11]), SIMD4<Float>(m[12], m[13], m[14], m[15])))
        }
        for _ in 0..<clipCount {
            guard let length = file.count(), length <= 64, let label = file.bytes(length),
                  let frames = file.count(), let cueCount = file.count(),
                  (1...10_000).contains(frames), cueCount <= 64 else { return nil }
            var cues: [Cue] = []
            for _ in 0..<cueCount {
                guard let time = file.float(), let kind = file.count() else { return nil }
                cues.append(Cue(time: time, kind: kind))
            }
            guard let poses = file.floats(frames * bones * 10), poses.allSatisfy({ $0.isFinite }) else { return nil }
            let name = String(decoding: label.prefix { $0 != 0 }, as: UTF8.self)
            clips.append(Clip(name: name, frames: frames, cues: cues, poses: poses))
        }
    }

    // MARK: Les poses

    /// La durée d'une animation : sa première et sa dernière image sont la même pose.
    func length(of clip: Int) -> Float {
        Float(max(1, clips[clip].frames - 1)) / framesPerSecond
    }

    /// La pose d'un os à `time` secondes du début d'une animation. Avant le début ou après la fin, la première ou
    /// la dernière image.
    func pose(clip: Int, bone: Int, at time: Float) -> Pose {
        let c = clips[clip]
        let exact = max(0, min(Float(c.frames - 1), time * framesPerSecond))
        let first = Int(exact.rounded(.down))
        let second = min(c.frames - 1, first + 1)
        func read(_ frame: Int) -> Pose {
            let k = (frame * boneCount + bone) * 10
            return Pose(place: SIMD3<Float>(c.poses[k], c.poses[k + 1], c.poses[k + 2]),
                        turn: simd_quatf(ix: c.poses[k + 3], iy: c.poses[k + 4], iz: c.poses[k + 5], r: c.poses[k + 6]),
                        scale: SIMD3<Float>(c.poses[k + 7], c.poses[k + 8], c.poses[k + 9]))
        }
        return first == second ? read(first) : read(first).mixed(with: read(second), exact - Float(first))
    }

    /// Tous les os à `time` secondes du début d'une animation.
    func poses(clip: Int, at time: Float) -> [Pose] {
        (0..<boneCount).map { pose(clip: clip, bone: $0, at: time) }
    }

    /// Où se trouve un sommet quand les os sont placés ainsi : la somme, pondérée par les poids du sommet, de ce
    /// que chaque os fait de sa place au repos. C'est le calcul que SceneKit fait pour tout le maillage ; il sert
    /// ici aux vérifications.
    func skinned(vertex: Int, bones: [simd_float4x4]) -> SIMD3<Float> {
        let rest = Reader.reals(positions, from: vertex * 3, count: 3)
        let share = Reader.reals(weights, from: vertex * 4, count: 4)
        let named = Reader.words(joints.subdata(in: (joints.startIndex + vertex * 8)..<(joints.startIndex + vertex * 8 + 8)))
        var sum = SIMD4<Float>(0, 0, 0, 0)
        for k in 0..<4 where share[k] > 0 {
            let bone = Int(named[k])
            let local = inverseBind[bone] * SIMD4<Float>(rest[0], rest[1], rest[2], 1)
            sum += (bones[bone] * local) * share[k]
        }
        return SIMD3<Float>(sum.x, sum.y, sum.z)
    }

    func rest(vertex: Int) -> SIMD3<Float> {
        let p = Reader.reals(positions, from: vertex * 3, count: 3)
        return SIMD3<Float>(p[0], p[1], p[2])
    }
}

/// Lit des nombres petit-boutistes dans un bloc d'octets, sans jamais dépasser la fin.
private struct Reader {
    private let data: Data
    private var at: Int

    init(_ data: Data) {
        self.data = data
        at = data.startIndex
    }

    mutating func bytes(_ count: Int) -> Data? {
        guard count >= 0, count <= data.endIndex - at else { return nil }
        defer { at += count }
        return data.subdata(in: at..<(at + count))
    }

    private mutating func raw() -> UInt32? {
        guard let four = bytes(4) else { return nil }
        return four.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self)) }
    }

    mutating func count() -> Int? { raw().map { Int($0) } }

    mutating func float() -> Float? { raw().map { Float(bitPattern: $0) } }

    mutating func floats(_ count: Int) -> [Float]? {
        guard let block = bytes(count * 4) else { return nil }
        return Reader.reals(block, from: 0, count: count)
    }

    /// `count` nombres réels d'un bloc, à partir du `from`-ième.
    static func reals(_ block: Data, from: Int, count: Int) -> [Float] {
        block.withUnsafeBytes { raw in
            (0..<count).map { Float(bitPattern: UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: (from + $0) * 4, as: UInt32.self))) }
        }
    }

    /// Tous les entiers sur deux octets d'un bloc.
    static func words(_ block: Data) -> [UInt16] {
        block.withUnsafeBytes { raw in
            (0..<(raw.count / 2)).map { UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 2, as: UInt16.self)) }
        }
    }
}

// MARK: - Le numéro

/// Ce que fait l'animal, en boucle : il attend, rugit, attend, saute. Tout se déduit du temps écoulé depuis qu'il
/// est exposé : le vrai et son reflet font donc exactement les mêmes gestes au même instant.
struct DinoScript {
    struct Step: Equatable {
        var clip: Int
        var start: Float
        var length: Float
    }

    /// Un repère sonore, à sa place dans la boucle.
    struct Mark: Equatable {
        var time: Float
        var kind: Int
    }

    private(set) var steps: [Step] = []
    private(set) var marks: [Mark] = []
    private(set) var period: Float = 0
    /// Le temps que prend le passage d'une animation à la suivante.
    let fade: Float

    /// - `order` : les animations, par leur nom, dans l'ordre du numéro. Un nom absent du fichier est sauté.
    /// - `fade` : le temps d'un passage d'une animation à la suivante, en secondes.
    init(model: DinoModel, order: [String] = ["Idle", "Attack", "Idle", "Jump"], fade: Float = 0.18) {
        self.fade = max(0.01, fade)
        for name in order {
            guard let clip = model.clips.firstIndex(where: { $0.name == name }) else { continue }
            let length = model.length(of: clip)
            for cue in model.clips[clip].cues where cue.time >= 0 && cue.time < length {
                marks.append(Mark(time: period + cue.time, kind: cue.kind))
            }
            steps.append(Step(clip: clip, start: period, length: length))
            period += length
        }
    }

    /// Où en est le numéro à `time` secondes : quelle étape, et depuis combien de temps.
    func place(at time: Float) -> (step: Int, local: Float) {
        guard period > 0, time.isFinite else { return (0, 0) }
        var u = time.truncatingRemainder(dividingBy: period)
        if u < 0 { u += period }
        let index = steps.lastIndex { $0.start <= u } ?? 0
        return (index, u - steps[index].start)
    }

    /// Tous les os à `time` secondes. Au début d'une étape, la pose glisse de la fin de l'étape précédente vers
    /// la nouvelle, pour qu'il n'y ait pas de saut d'une animation à l'autre.
    func poses(model: DinoModel, at time: Float) -> [DinoModel.Pose] {
        guard !steps.isEmpty else { return [] }
        let (index, local) = place(at: time)
        let now = model.poses(clip: steps[index].clip, at: local)
        guard local < fade, steps.count > 1 else { return now }
        let before = steps[(index + steps.count - 1) % steps.count]
        let end = model.poses(clip: before.clip, at: before.length)
        let x = local / fade
        let share = x * x * (3 - 2 * x)
        return zip(end, now).map { $0.mixed(with: $1, share) }
    }

    /// Les repères sonores franchis entre deux instants, `after` exclu et `upTo` compris, dans l'ordre.
    func crossed(after: Float, upTo: Float) -> [Mark] {
        guard period > 0, upTo > after, after.isFinite, upTo.isFinite else { return [] }
        var found: [Mark] = []
        var turn = (after / period).rounded(.down)
        while turn * period <= upTo {
            for mark in marks {
                let at = turn * period + mark.time
                if at > after, at <= upTo { found.append(Mark(time: at, kind: mark.kind)) }
            }
            turn += 1
        }
        return found.sorted { $0.time < $1.time }
    }
}

/// Décide quand un son doit partir. Un son ne part que si le temps avance d'une image à l'autre : après une pause
/// (l'app revient au premier plan) ou si le temps est figé, rien n'est rattrapé.
struct CueTracker {
    private var last: Float?
    /// Au-delà de ce temps entre deux images, ce n'est plus une animation qui se déroule : c'est un saut.
    static let longest: Float = 0.25

    mutating func advance(to time: Float, in script: DinoScript) -> [DinoScript.Mark] {
        let previous = last
        last = time
        guard let previous, time > previous, time - previous <= CueTracker.longest else { return [] }
        return script.crossed(after: previous, upTo: time)
    }
}

// MARK: - L'objet exposé

enum Dinosaur {
    struct Kind {
        let file: String
        let accent: UInt32
        let voice: SoundBoard.Cue
        /// Le volume du choc au sol : l'animal le plus lourd frappe le plus fort.
        let thud: Float
        /// Le temps d'un passage d'une animation à la suivante : un animal lourd change de geste plus lentement.
        let fade: Float
        /// La force de ses lampes (1 : celle qui convient à une robe de teinte moyenne) et la part de sa propre
        /// couleur qu'il garde dans l'ombre. Une robe claire demande moins de l'une et de l'autre.
        let light: Float
        let glow: CGFloat
    }

    static let kinds: [String: Kind] = [
        "trex": Kind(file: "trex", accent: 0xB6F08A, voice: .trexRoar, thud: 0.8, fade: 0.18, light: 0.75, glow: 0.22),
        "diplodocus": Kind(file: "diplodocus", accent: 0xFFD49A, voice: .diplodocusCall, thud: 1, fade: 0.35, light: 0.45, glow: 0.14),
    ]

    /// La catégorie des lampes de l'animal : elles n'éclairent que lui, ni les murs, ni le sol, ni le socle.
    static let lampCategory = 1 << 4

    /// Le numéro d'un dinosaure : il attend, donne de la voix, attend, saute.
    static func script(_ id: String, model: DinoModel) -> DinoScript {
        DinoScript(model: model, fade: kinds[id]?.fade ?? 0.18)
    }

    /// La taille de l'animal sur le plateau : son plus grand rayon, en hauteurs d'objet.
    static let radius: Float = 0.58
    /// Le rayon de ses appuis au sol, en hauteurs d'objet.
    static let stance: Float = 0.12

    private static let lock = NSLock()
    private static var loaded: [String: DinoModel] = [:]

    /// Le modèle d'un dinosaure, lu une fois dans les ressources de l'app.
    static func model(_ id: String) -> DinoModel? {
        lock.lock()
        defer { lock.unlock() }
        if let known = loaded[id] { return known }
        guard let kind = kinds[id], let url = Bundle.main.url(forResource: kind.file, withExtension: "dino"),
              let data = try? Data(contentsOf: url), let model = DinoModel(data: data) else { return nil }
        loaded[id] = model
        return model
    }

    static func exhibit(_ id: String) -> Exhibit? {
        guard let kind = kinds[id], let model = Dinosaur.model(id) else { return nil }
        let e = Exhibit()
        e.accent = UIColor(hex: kind.accent)
        // L'animal est plus large que les autres objets : la scène doit le savoir pour régler ses plans de coupe,
        // et le socle s'élargit pour le porter en entier, lui et son reflet.
        e.reach = radius + 0.04
        e.spread = radius + 0.04
        // Un animal est plus long que haut : son milieu est bas, et ses pattes sont près de son axe. Dans le
        // coin, il est donc posé près de la charnière, pour que son corps soit à cheval sur le pli.
        e.middle = model.height * radius / 2
        e.stance = Dinosaur.stance

        let act = Dinosaur.script(id, model: model)
        let body = DinoBody(model, glow: kind.glow)
        body.node.simdScale = SIMD3<Float>(repeating: radius)
        // De trois quarts au départ : le plateau l'amène de face au moment du premier rugissement.
        body.node.eulerAngles.y = -0.6
        e.node.addChildNode(body.node)
        body.set(act.poses(model: model, at: 0))

        // Deux lampes douces, haut placées, loin devant et loin derrière l'animal : il est éclairé de la tête à la
        // queue quel que soit le côté qu'il présente, sans qu'aucune face ne soit brûlée.
        // Elles sont attachées à l'animal et tournent avec lui ; leur place est donnée en hauteurs d'objet. Elles
        // n'éclairent que lui : en tournant, elles passeraient sinon tout près des murs et les blanchiraient.
        let spots: [(z: Float, unit: Float)] = [(z: 1.5, unit: 50 * kind.light), (z: -1.5, unit: 35 * kind.light)]
        var lit: [(lamp: SCNLight, unit: Float)] = []
        for spot in spots {
            let lamp = SCNLight()
            lamp.type = .omni
            lamp.color = UIColor(hex: 0xFFF4E0)
            lamp.categoryBitMask = lampCategory
            let holder = SCNNode()
            holder.light = lamp
            holder.simdPosition = SIMD3<Float>(0, 1, spot.z) / radius
            body.node.addChildNode(holder)
            lit.append((lamp: lamp, unit: spot.unit))
        }
        let lamps = lit

        var cues = CueTracker()
        e.animate = { [unowned e] t in
            for entry in lamps {
                e.power(entry.lamp, entry.unit)
            }
            body.set(act.poses(model: model, at: t))
            let marks = cues.advance(to: t, in: act)
            guard !e.silent, !marks.isEmpty else { return }
            // Le son est joué sur le fil principal ; l'image, elle, est déjà en route.
            DispatchQueue.main.async {
                for mark in marks {
                    if mark.kind == DinoModel.Cue.voice {
                        SoundBoard.shared.play(kind.voice)
                    } else {
                        SoundBoard.shared.play(.step, volume: kind.thud)
                    }
                }
            }
        }
        return e
    }
}

/// Le corps d'un dinosaure dans la scène : un maillage, et un nœud par os. Placer les os déforme le maillage.
final class DinoBody {
    let node = SCNNode()
    private let bones: [SCNNode]

    /// - `glow` : la part de sa propre couleur que la matière garde dans l'ombre.
    init(_ model: DinoModel, glow: CGFloat = 0.2) {
        let count = model.vertexCount
        let vertices = SCNGeometrySource(data: model.positions, semantic: .vertex, vectorCount: count, usesFloatComponents: true,
                                         componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
        let normals = SCNGeometrySource(data: model.normals, semantic: .normal, vectorCount: count, usesFloatComponents: true,
                                        componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
        let weights = SCNGeometrySource(data: model.weights, semantic: .boneWeights, vectorCount: count, usesFloatComponents: true,
                                        componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
        let joints = SCNGeometrySource(data: model.joints, semantic: .boneIndices, vectorCount: count, usesFloatComponents: false,
                                       componentsPerVector: 4, bytesPerComponent: 2, dataOffset: 0, dataStride: 8)
        var elements: [SCNGeometryElement] = []
        var materials: [SCNMaterial] = []
        for paint in model.paints {
            let start = model.indices.startIndex + paint.first * 6
            elements.append(SCNGeometryElement(data: model.indices.subdata(in: start..<(start + paint.count * 6)),
                                               primitiveType: .triangles, primitiveCount: paint.count, bytesPerIndex: 2))
            // Un peu de sa propre couleur, même dans l'ombre : la face que les lampes n'atteignent pas reste lisible.
            let material = Mat.solid(paint.hex, rough: 0.72, glow: paint.hex, glowPower: glow)
            // Le reflet est le même animal retourné par un miroir : ses faces doivent se voir des deux côtés.
            material.isDoubleSided = true
            materials.append(material)
        }
        let geometry = SCNGeometry(sources: [vertices, normals], elements: elements)
        geometry.materials = materials

        let skeleton = SCNNode()
        bones = (0..<model.boneCount).map { _ in SCNNode() }
        bones.forEach { skeleton.addChildNode($0) }
        node.addChildNode(skeleton)

        // Le maillage et le squelette ont le même parent et le maillage n'est pas déplacé : quel que soit le repère
        // dans lequel SceneKit compose les os, le résultat est le même.
        let mesh = SCNNode(geometry: geometry)
        // Éclairé par la pièce comme tout le reste (catégorie ordinaire), et en plus par ses propres lampes.
        mesh.categoryBitMask = 1 | Dinosaur.lampCategory
        let skinner = SCNSkinner(baseGeometry: geometry, bones: bones,
                                 boneInverseBindTransforms: model.inverseBind.map { NSValue(scnMatrix4: SCNMatrix4($0)) },
                                 boneWeights: weights, boneIndices: joints)
        skinner.skeleton = skeleton
        mesh.skinner = skinner
        // Le système ne connaît que la boîte de la pose de repos : on lui donne celle de toutes les poses, sinon
        // l'animal disparaîtrait par moments au bord de l'image.
        mesh.boundingBox = (min: SCNVector3(-1.05, model.low - 0.05, -1.05), max: SCNVector3(1.05, model.high + 0.05, 1.05))
        node.addChildNode(mesh)
    }

    /// Place chaque os.
    func set(_ poses: [DinoModel.Pose]) {
        for (bone, pose) in zip(bones, poses) {
            bone.simdTransform = pose.matrix
        }
    }
}
