import XCTest
import SceneKit
import simd
@testable import Holofold

/// Les dinosaures animés : les fichiers embarqués, la déformation du maillage, le numéro et ses sons.
/// Les positions de référence ont été calculées hors de l'app, à partir des fichiers d'origine de l'auteur.
final class DinosaurTests: XCTestCase {
    private func load(_ id: String, file: StaticString = #filePath, line: UInt = #line) throws -> DinoModel {
        try XCTUnwrap(Dinosaur.model(id), "le fichier de « \(id) » manque ou ne se lit pas", file: file, line: line)
    }

    private func raw(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "dino"))
        return try Data(contentsOf: url)
    }

    private func close(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ accuracy: Float, _ what: String,
                       file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertLessThan(simd_length(a - b), accuracy, "\(what) : \(a) au lieu de \(b)", file: file, line: line)
    }

    // MARK: Les fichiers

    func testBothFilesLoadWithTheirMeshBonesAndAnimations() throws {
        let trex = try load("trex")
        XCTAssertEqual(trex.vertexCount, 3432)
        XCTAssertEqual(trex.triangleCount, 1820)
        XCTAssertEqual(trex.boneCount, 29)
        XCTAssertEqual(trex.paints.count, 5)
        XCTAssertEqual(trex.clips.map(\.name), ["Idle", "Attack", "Jump"])
        XCTAssertEqual(trex.clips.map(\.frames), [61, 29, 36])
        XCTAssertEqual(trex.framesPerSecond, 24)

        let diplodocus = try load("diplodocus")
        XCTAssertEqual(diplodocus.vertexCount, 2870)
        XCTAssertEqual(diplodocus.triangleCount, 1442)
        XCTAssertEqual(diplodocus.boneCount, 29)
        XCTAssertEqual(diplodocus.paints.count, 2)
        XCTAssertEqual(diplodocus.clips.map(\.name), ["Idle", "Attack", "Jump"])
        XCTAssertEqual(diplodocus.clips.map(\.frames), [103, 46, 45])

        for model in [trex, diplodocus] {
            // Les matières se partagent tous les triangles, sans trou ni recouvrement.
            var next = 0
            for paint in model.paints.sorted(by: { $0.first < $1.first }) {
                XCTAssertEqual(paint.first, next)
                next += paint.count
            }
            XCTAssertEqual(next, model.triangleCount)
            // L'animal est posé sur le sol, et son plus grand rayon vaut 1.
            XCTAssertGreaterThan(model.height, 0.3)
            XCTAssertLessThan(model.height, model.high + 1e-4)
            XCTAssertGreaterThan(model.low, -0.05)
            XCTAssertLessThan(model.high, 1.5)
        }
    }

    func testDamagedFilesAreRefused() throws {
        let good = try raw("trex")
        XCTAssertNotNil(DinoModel(data: good))
        XCTAssertNil(DinoModel(data: Data()))
        for length in [3, 8, 44, 100, good.count / 2, good.count - 1] {
            XCTAssertNil(DinoModel(data: good.prefix(length)), "fichier coupé à \(length) octets")
        }
        var renamed = good
        renamed[0] = 0x58
        XCTAssertNil(DinoModel(data: renamed))
        var version = good
        version[4] = 9
        XCTAssertNil(DinoModel(data: version))
        // Un sommet qui nomme un os inexistant : l'en-tête (44 octets), 5 matières (12 chacune), les positions et
        // les normales (12 par sommet chacune), puis les os de chaque sommet.
        var stray = good
        stray[44 + 5 * 12 + 3432 * 24] = 200
        XCTAssertNil(DinoModel(data: stray))
    }

    // MARK: La déformation

    func testBindPoseLeavesEveryVertexAtRest() throws {
        for id in ["trex", "diplodocus"] {
            let model = try load(id)
            let bind = model.inverseBind.map { simd_inverse($0) }
            for vertex in stride(from: 0, to: model.vertexCount, by: 37) {
                close(model.skinned(vertex: vertex, bones: bind), model.rest(vertex: vertex), 2e-4, "\(id), sommet \(vertex)")
            }
        }
    }

    func testAnimatedPosesMatchTheAuthorsFiles() throws {
        let trex = try load("trex")
        let attack = try XCTUnwrap(trex.clips.firstIndex { $0.name == "Attack" })
        // Image 9 de l'attaque : la tête plonge vers l'avant.
        var bones = trex.poses(clip: attack, at: 9.0 / 24).map(\.matrix)
        close(trex.rest(vertex: 0), SIMD3<Float>(0.04074, 0.7127, 0.83799), 1e-4, "repos 0")
        close(trex.skinned(vertex: 0, bones: bones), SIMD3<Float>(-0.05645, 0.79045, 0.70269), 5e-4, "T-Rex 0")
        close(trex.skinned(vertex: 1716, bones: bones), SIMD3<Float>(0.09655, 0.2519, -0.49977), 5e-4, "T-Rex 1716")
        close(trex.skinned(vertex: 3431, bones: bones), SIMD3<Float>(-0.07684, 0.59944, 0.64203), 5e-4, "T-Rex 3431")

        let diplodocus = try load("diplodocus")
        let whip = try XCTUnwrap(diplodocus.clips.firstIndex { $0.name == "Attack" })
        bones = diplodocus.poses(clip: whip, at: 15.0 / 24).map(\.matrix)
        close(diplodocus.rest(vertex: 0), SIMD3<Float>(0.05079, 0.18668, 0.20479), 1e-4, "repos 0")
        close(diplodocus.skinned(vertex: 0, bones: bones), SIMD3<Float>(0.11101, 0.15303, 0.13962), 5e-4, "Diplodocus 0")
        close(diplodocus.skinned(vertex: 1435, bones: bones), SIMD3<Float>(-0.00336, 0.15352, 0.14234), 5e-4, "Diplodocus 1435")
        close(diplodocus.skinned(vertex: 2869, bones: bones), SIMD3<Float>(-0.07474, 0.18509, -0.13791), 5e-4, "Diplodocus 2869")
    }

    // MARK: Le numéro

    func testTheActLoopsWithoutAJump() throws {
        let model = try load("trex")
        let script = Dinosaur.script("trex", model: model)
        XCTAssertEqual(script.steps.count, 4)
        XCTAssertEqual(script.period, 2.5 + 28.0 / 24 + 2.5 + 35.0 / 24, accuracy: 1e-4)

        // Un tour plus tard, la même pose.
        for time in [0.3, 2.9, 4.1, 6.9] as [Float] {
            let now = script.poses(model: model, at: time), later = script.poses(model: model, at: time + script.period)
            for (a, b) in zip(now, later) {
                close(a.place, b.place, 1e-3, "pose à \(time) s")
            }
        }
        // Au début d'une étape, la pose est celle de la fin de l'étape précédente ; passé le fondu, celle de la nouvelle.
        for index in 1..<script.steps.count {
            let step = script.steps[index], before = script.steps[index - 1]
            let end = model.poses(clip: before.clip, at: before.length)
            let start = script.poses(model: model, at: step.start + 1e-5)
            for (a, b) in zip(start, end) {
                close(a.place, b.place, 1e-3, "début de l'étape \(index)")
            }
            let after = script.poses(model: model, at: step.start + script.fade + 0.01)
            let plain = model.poses(clip: step.clip, at: script.fade + 0.01)
            for (a, b) in zip(after, plain) {
                close(a.place, b.place, 1e-3, "après le fondu de l'étape \(index)")
            }
        }
        // D'une image à la suivante (120 par seconde), aucun os ne saute.
        var previous = script.poses(model: model, at: 0)
        var widest: Float = 0
        for k in 1...Int(script.period * 120) {
            let now = script.poses(model: model, at: Float(k) / 120)
            for (a, b) in zip(previous, now) {
                widest = max(widest, simd_length(a.place - b.place))
            }
            previous = now
        }
        XCTAssertLessThan(widest, 0.12, "le plus grand déplacement d'un os en 1/120 s")
    }

    func testEachSoundStartsOncePerLoopAndNeverAfterAPause() throws {
        for id in ["trex", "diplodocus"] {
            let model = try load(id)
            let script = Dinosaur.script(id, model: model)
            XCTAssertEqual(script.marks.filter { $0.kind == DinoModel.Cue.voice }.count, 1, id)
            XCTAssertEqual(script.marks.filter { $0.kind == DinoModel.Cue.thud }.count, 2, id)

            var tracker = CueTracker()
            var voices: [Float] = [], thuds = 0
            let frames = Int(script.period * 3 * 60)
            for k in 0...frames {
                for mark in tracker.advance(to: Float(k) / 60, in: script) {
                    if mark.kind == DinoModel.Cue.voice { voices.append(mark.time) } else { thuds += 1 }
                }
            }
            XCTAssertEqual(voices.count, 3, "\(id) : une voix par tour")
            XCTAssertEqual(thuds, 6, "\(id) : deux chocs par tour")
            // La voix part au début de l'attaque, qui suit le premier repos.
            let attack = script.steps[1]
            XCTAssertEqual(voices[0], attack.start, accuracy: 0.05)
            XCTAssertEqual(voices[1] - voices[0], script.period, accuracy: 1e-3)

            // L'app revient au premier plan après une pause : rien n'est rattrapé.
            var paused = CueTracker()
            XCTAssertTrue(paused.advance(to: 1, in: script).isEmpty)
            XCTAssertTrue(paused.advance(to: 1 + script.period * 2, in: script).isEmpty)
            // Le temps est figé (capture d'écran) : aucun son.
            var frozen = CueTracker()
            for _ in 0..<10 {
                XCTAssertTrue(frozen.advance(to: attack.start + 0.04, in: script).isEmpty)
            }
        }
    }

    // MARK: Dans la scène

    func testTheGalleryShowsBothAnimalsAndTheReflectionFollowsInSilence() throws {
        for id in ["trex", "diplodocus"] {
            XCTAssertTrue(Gallery.all.contains { $0.id == id }, id)
            let model = try load(id)
            let object = Gallery.build(id), twin = Gallery.build(id).asReflection()
            XCTAssertFalse(object.silent)
            XCTAssertTrue(twin.silent, "le reflet ne fait pas de bruit")
            XCTAssertFalse(object.still)
            // Le socle s'élargit pour porter l'animal entier ; celui des autres objets ne change pas.
            XCTAssertGreaterThan(object.spread, Dinosaur.radius)
            XCTAssertEqual(Gallery.build("planet").spread, Exhibit.footprint)
            // Dans le coin, c'est le milieu de l'animal qui est amené sur le pli : il est plus bas que celui
            // d'un objet ordinaire, et ses appuis sont plus près de son axe.
            XCTAssertEqual(object.middle, model.height * Dinosaur.radius / 2, accuracy: 1e-6)
            XCTAssertLessThan(object.middle, Layout.cornerPivot)
            XCTAssertGreaterThan(object.middle, 0.05)
            XCTAssertEqual(object.stance, Dinosaur.stance)
            XCTAssertEqual(Gallery.build("planet").middle, Layout.cornerPivot)
            XCTAssertEqual(Gallery.build("planet").stance, Layout.cornerStance)
            XCTAssertEqual(Room.Key(layout: Layout(), depth: 0.22, frame: 0).spread, Exhibit.footprint)

            var skinned: SCNNode?
            object.node.enumerateHierarchy { node, _ in
                if node.skinner != nil { skinned = node }
            }
            let mesh = try XCTUnwrap(skinned)
            let skinner = try XCTUnwrap(mesh.skinner)
            XCTAssertEqual(skinner.bones.count, model.boneCount)
            XCTAssertEqual(mesh.geometry?.elements.count, model.paints.count)
            XCTAssertEqual(mesh.geometry?.materials.count, model.paints.count)

            // Le vrai et son reflet : les mêmes os, au même endroit, au même instant.
            object.animate?(3.1)
            twin.animate?(3.1)
            var twinMesh: SCNNode?
            twin.node.enumerateHierarchy { node, _ in
                if node.skinner != nil { twinMesh = node }
            }
            let other = try XCTUnwrap(twinMesh?.skinner)
            let script = Dinosaur.script(id, model: model)
            let wanted = script.poses(model: model, at: 3.1).map(\.matrix)
            for (index, bone) in skinner.bones.enumerated() {
                XCTAssertEqual(bone.simdTransform, other.bones[index].simdTransform)
                close(SIMD3<Float>(bone.simdTransform.columns.3.x, bone.simdTransform.columns.3.y, bone.simdTransform.columns.3.z),
                      SIMD3<Float>(wanted[index].columns.3.x, wanted[index].columns.3.y, wanted[index].columns.3.z), 1e-5, "os \(index)")
            }
        }
    }

    /// Le mouvement d'un objet part de l'instant où il est exposé, et une capture peut le figer.
    func testAnExhibitStartsItsActWhenItIsShown() throws {
        let model = try load("trex")
        let script = Dinosaur.script("trex", model: model)
        let engine = SpatialDepthEngine()
        engine.set(tuning: Tuning())
        engine.set(layout: Layout(width: 0.07, wallHeight: 0.15, floorDepth: 0, lift: .pi / 2), mount: SIMD2<Float>(0, 0.069), pad: false)
        _ = engine.prepare(at: 50)
        _ = engine.prepare(at: 57)

        func bones(of exhibit: Exhibit) throws -> [SCNNode] {
            var found: SCNSkinner?
            exhibit.node.enumerateHierarchy { node, _ in
                if let skinner = node.skinner { found = skinner }
            }
            return try XCTUnwrap(found).bones
        }
        func place(_ node: SCNNode) -> SIMD3<Float> {
            SIMD3<Float>(node.simdTransform.columns.3.x, node.simdTransform.columns.3.y, node.simdTransform.columns.3.z)
        }

        // Exposé sept secondes après le démarrage : il commence quand même par le début.
        let object = Gallery.build("trex")
        engine.show(object, reflection: Gallery.build("trex").asReflection())
        _ = engine.prepare(at: 57.1)
        var wanted = script.poses(model: model, at: 0)
        for (bone, pose) in zip(try bones(of: object), wanted) {
            close(place(bone), pose.place, 1e-4, "à l'arrivée")
        }
        _ = engine.prepare(at: 58.1)
        wanted = script.poses(model: model, at: 1)
        for (bone, pose) in zip(try bones(of: object), wanted) {
            close(place(bone), pose.place, 1e-3, "une seconde après")
        }
        XCTAssertTrue(object.node.parent === engine.scenes.room.stand)

        // Temps figé : la pose et le plateau sont ceux de l'instant demandé, quoi que dise l'horloge.
        engine.set(clock: 2.9)
        _ = engine.prepare(at: 70)
        _ = engine.prepare(at: 75)
        wanted = script.poses(model: model, at: 2.9)
        for (bone, pose) in zip(try bones(of: object), wanted) {
            close(place(bone), pose.place, 1e-4, "temps figé")
        }
        XCTAssertEqual(engine.scenes.room.stand.eulerAngles.y, 0.14 * 2.9, accuracy: 1e-4)
    }

    // MARK: Les sons

    func testEverySoundFileCanBeRead() throws {
        let board = SoundBoard.shared
        let lengths: [SoundBoard.Cue: TimeInterval] = [.trexRoar: 1.32, .diplodocusCall: 2.30, .step: 0.29, .holoRise: 1.75, .holoFall: 0.72, .festive: 4.6,
                                                        .spaceShot: 0.16, .spaceBoom: 0.70, .spaceHurt: 0.45]
        for cue in SoundBoard.Cue.allCases {
            let player = try XCTUnwrap(board.player(cue), "le son « \(cue.rawValue) » manque ou ne se lit pas")
            XCTAssertEqual(player.duration, try XCTUnwrap(lengths[cue]), accuracy: 0.12, cue.rawValue)
            XCTAssertGreaterThanOrEqual(player.numberOfChannels, 1)
        }
        // Sons coupés : rien ne part.
        let before = board.muted
        board.muted = true
        board.play(.step)
        XCTAssertFalse(try XCTUnwrap(board.player(.step)).isPlaying)
        board.muted = before
    }

    func testTheSoundSettingIsOnByDefaultAndIsKept() throws {
        let old = Data(#"{"exhibit":"rocket","welcomed":true}"#.utf8)
        XCTAssertTrue(try JSONDecoder().decode(Tuning.self, from: old).sound)
        var quiet = Tuning()
        quiet.sound = false
        let again = try JSONDecoder().decode(Tuning.self, from: JSONEncoder().encode(quiet))
        XCTAssertFalse(again.sound)
        XCTAssertEqual(again, quiet)
    }
}
