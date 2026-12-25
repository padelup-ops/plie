import Metal
import SceneKit
import UIKit
import XCTest
@testable import Holofold

/// Les objets de NVIDIA SimReady : le lecteur de leurs fichiers, leurs matières, leur place dans la galerie.
final class SimReadyTests: XCTestCase {
    // MARK: Un fichier écrit à la main

    private struct Recipe {
        var magic = "SIMR"
        var version: UInt32 = 1
        var radius: Float = 0.3
        var height: Float = 0.5
        var paint: UInt32 = 0
        var lastIndex: UInt16 = 2
        var color: Int32 = 0
        var settings: Int32 = -1
        var flags: UInt32 = 0
        var roughness: Float = 0.4
        var opacity: UInt8 = 255
    }

    private func picture() -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4), format: format).image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        return image.jpegData(compressionQuality: 0.9) ?? Data()
    }

    /// Un fichier « .simr » minimal : une image, une matière, un triangle.
    private func file(_ recipe: Recipe = Recipe()) -> Data {
        var d = Data(recipe.magic.utf8)
        func u32(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { d.append(contentsOf: $0) } }
        func i32(_ value: Int32) { u32(UInt32(bitPattern: value)) }
        func f32(_ value: Float) { u32(value.bitPattern) }
        func u16(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { d.append(contentsOf: $0) } }
        func i16(_ value: Int16) { u16(UInt16(bitPattern: value)) }
        func pad() { while d.count % 4 != 0 { d.append(0) } }

        u32(recipe.version)
        u32(1); u32(1); u32(1); u32(0)
        f32(recipe.radius); f32(recipe.height); f32(0.25); f32(0)

        let jpeg = picture()
        u32(4); u32(4); u32(UInt32(jpeg.count))
        d.append(jpeg)
        pad()

        d.append(contentsOf: [51, 102, 204, recipe.opacity])
        f32(recipe.roughness); f32(1)
        d.append(contentsOf: [255, 0, 0, 0])
        i32(recipe.color); i32(-1); i32(recipe.settings); u32(recipe.flags)

        u32(recipe.paint); u32(3); u32(3); u32(2)
        f32(-0.1); f32(0); f32(-0.1); f32(0.2); f32(0.5); f32(0.2)
        f32(0.25); f32(0.5); f32(0.5); f32(0.25)
        // Les places.
        for corner: [UInt16] in [[0, 0, 0], [65535, 0, 65535], [0, 65535, 0]] { corner.forEach(u16) }
        pad()
        // Les normales : vers +z, vers +x, vers -y.
        for normal: [Int16] in [[0, 0], [32767, 0], [0, -32767]] { normal.forEach(i16) }
        pad()
        // Les tangentes : un premier nombre impair dit « signe + ».
        for tangent: [Int16] in [[32767, 0], [0, 32767], [-32767, 0]] { tangent.forEach(i16) }
        pad()
        for mark: [UInt16] in [[0, 0], [65535, 65535], [0, 65535]] { mark.forEach(u16) }
        pad()
        [0, 1, recipe.lastIndex].forEach(u16)
        pad()
        return d
    }

    private func floats(_ data: Data) -> [Float] {
        data.withUnsafeBytes { raw in
            (0..<(raw.count / 4)).map { raw.loadUnaligned(fromByteOffset: $0 * 4, as: Float.self) }
        }
    }

    private func assertClose(_ got: [Float], _ wanted: [Float], _ message: String, line: UInt = #line) {
        XCTAssertEqual(got.count, wanted.count, message, line: line)
        for (a, b) in zip(got, wanted) {
            XCTAssertEqual(a, b, accuracy: 1e-4, message, line: line)
        }
    }

    func testAFileIsReadExactly() {
        guard let model = SimModel(data: file()) else { return XCTFail("le fichier est lisible") }
        XCTAssertEqual(model.radius, 0.3, accuracy: 1e-6)
        XCTAssertEqual(model.height, 0.5, accuracy: 1e-6)
        XCTAssertEqual(model.realHeight, 0.25, accuracy: 1e-6)
        XCTAssertEqual(model.images.count, 1)
        XCTAssertNotNil(UIImage(data: model.images[0]))
        XCTAssertEqual(model.paints.count, 1)
        let paint = model.paints[0]
        XCTAssertEqual(paint.tint.x, 0.2, accuracy: 1e-4)
        XCTAssertEqual(paint.tint.y, 0.4, accuracy: 1e-4)
        XCTAssertEqual(paint.tint.z, 0.8, accuracy: 1e-4)
        XCTAssertEqual(paint.tint.w, 1, accuracy: 1e-4)
        XCTAssertEqual(paint.roughness, 0.4, accuracy: 1e-6)
        XCTAssertEqual(paint.metalness, 1, accuracy: 1e-6)
        XCTAssertEqual(paint.glow, SIMD3<Float>(1, 0, 0))
        XCTAssertEqual(paint.color, 0)
        XCTAssertNil(paint.normal)
        XCTAssertNil(paint.settings)
        XCTAssertFalse(paint.glass || paint.roughMap || paint.metalMap || paint.occlusionMap)

        XCTAssertEqual(model.pieces.count, 1)
        XCTAssertEqual(model.triangleCount, 1)
        XCTAssertEqual(model.vertexCount, 3)
        let piece = model.pieces[0]
        XCTAssertEqual(piece.bytesPerIndex, 2)
        assertClose(floats(piece.positions), [-0.1, 0, -0.1, 0.1, 0, 0.1, -0.1, 0.5, -0.1], "les places")
        assertClose(floats(piece.normals), [0, 0, 1, 1, 0, 0, 0, -1, 0], "les normales")
        assertClose(floats(piece.tangents), [1, 0, 0, 1, 0, 1, 0, -1, -1, 0, 0, 1], "les tangentes et leur signe")
        // v est compté vers le haut dans le fichier, vers le bas dans SceneKit.
        assertClose(floats(piece.coords), [0.25, 0.5, 0.75, 0.25, 0.25, 0.25], "les coordonnées de texture")
        XCTAssertEqual([UInt8](piece.indices), [0, 0, 1, 0, 2, 0])
    }

    func testABrokenFileIsRefused() {
        let good = file()
        XCTAssertNotNil(SimModel(data: good))
        XCTAssertNil(SimModel(data: Data()))
        // Tronqué où que ce soit, ou suivi d'octets en trop.
        for cut in [1, 2, 3, 7, 12, 30, 60, good.count / 2, good.count - 40, good.count - 4] {
            XCTAssertNil(SimModel(data: good.prefix(good.count - cut)), "tronqué de \(cut)")
        }
        XCTAssertNil(SimModel(data: good + Data([0, 0, 0, 0])), "des octets en trop")
        XCTAssertNil(SimModel(data: file(Recipe(magic: "SIMX"))))
        XCTAssertNil(SimModel(data: file(Recipe(version: 2))))
        XCTAssertNil(SimModel(data: file(Recipe(radius: 0.6))), "plus large que permis")
        XCTAssertNil(SimModel(data: file(Recipe(radius: 0))))
        XCTAssertNil(SimModel(data: file(Recipe(height: 1.4))), "plus haut que permis")
        XCTAssertNil(SimModel(data: file(Recipe(paint: 1))), "une matière qui n'existe pas")
        XCTAssertNil(SimModel(data: file(Recipe(lastIndex: 3))), "un sommet qui n'existe pas")
        XCTAssertNil(SimModel(data: file(Recipe(color: 4))), "une image qui n'existe pas")
        XCTAssertNil(SimModel(data: file(Recipe(color: -2))))
        XCTAssertNil(SimModel(data: file(Recipe(flags: UInt32(SimModel.roughMapFlag)))), "des réglages sans leur image")
        XCTAssertNil(SimModel(data: file(Recipe(roughness: 1.5))))
        XCTAssertNil(SimModel(data: file(Recipe(roughness: .nan))))
        // Le même fichier lu au milieu d'un bloc plus grand : les positions ne dépendent pas du début du bloc.
        let shifted = (Data([9, 9, 9]) + good).dropFirst(3)
        XCTAssertEqual(SimModel(data: shifted)?.vertexCount, 3)
    }

    func testDirectionsAreUnfoldedFromTheirOctahedron() {
        let cases: [(SIMD2<Float>, SIMD3<Float>)] = [
            (SIMD2(0, 0), SIMD3(0, 0, 1)), (SIMD2(1, 0), SIMD3(1, 0, 0)), (SIMD2(0, -1), SIMD3(0, -1, 0)),
            (SIMD2(1, 1), SIMD3(0, 0, -1)), (SIMD2(0.5, 0.5), SIMD3(0.7071, 0.7071, 0)),
            (SIMD2(-0.75, 0.75), SIMD3(-0.4082, 0.4082, -0.8165)),
        ]
        for (packed, wanted) in cases {
            let got = SimModel.direction(packed.x, packed.y)
            XCTAssertEqual(simd_length(got), 1, accuracy: 1e-5)
            XCTAssertEqual(simd_distance(got, wanted), 0, accuracy: 1e-3, "\(packed)")
        }
    }

    func testTheNodeCarriesTheGeometry() {
        guard let model = SimModel(data: file()) else { return XCTFail("le fichier est lisible") }
        let node = model.node()
        XCTAssertEqual(node.childNodes.count, 1)
        guard let geometry = node.childNodes.first?.geometry else { return XCTFail("un maillage") }
        XCTAssertEqual(geometry.sources(for: .vertex).first?.vectorCount, 3)
        XCTAssertEqual(geometry.sources(for: .normal).first?.componentsPerVector, 3)
        XCTAssertEqual(geometry.sources(for: .tangent).first?.componentsPerVector, 4)
        XCTAssertEqual(geometry.sources(for: .texcoord).first?.componentsPerVector, 2)
        XCTAssertEqual(geometry.elements.count, 1)
        XCTAssertEqual(geometry.elements.first?.primitiveCount, 1)
        XCTAssertEqual(geometry.elements.first?.primitiveType, .triangles)
        let box = geometry.boundingBox
        XCTAssertEqual(box.min.y, 0, accuracy: 1e-5)
        XCTAssertEqual(box.max.y, 0.5, accuracy: 1e-5)
        XCTAssertEqual(box.max.x, 0.1, accuracy: 1e-5)
        guard let skin = geometry.firstMaterial else { return XCTFail("une matière") }
        XCTAssertEqual(skin.lightingModel, .physicallyBased)
        XCTAssertTrue(skin.diffuse.contents is UIImage, "l'image de couleur")
        XCTAssertEqual((skin.roughness.contents as? NSNumber)?.floatValue ?? -1, 0.4, accuracy: 1e-5)
        XCTAssertEqual((skin.metalness.contents as? NSNumber)?.floatValue ?? -1, 1, accuracy: 1e-5)
        XCTAssertTrue(skin.emission.contents is UIColor)
        XCTAssertEqual(skin.transparency, 1)
        XCTAssertTrue(skin.isDoubleSided, "comme dans le jeu de données")
        XCTAssertEqual(node.childNodes.first?.opacity, 1)
        XCTAssertEqual(node.childNodes.first?.renderingOrder, 0)

        // Le même triangle en verre clair : son nœud est presque transparent, et dessiné après le reste.
        guard let pane = SimModel(data: file(Recipe(color: -1, flags: UInt32(SimModel.glassFlag), opacity: 89)))?.node().childNodes.first else {
            return XCTFail("un morceau de verre")
        }
        XCTAssertEqual(pane.opacity, CGFloat(SimModel.clearGlass), accuracy: 1e-5)
        XCTAssertEqual(pane.renderingOrder, 1)
        XCTAssertEqual(pane.geometry?.firstMaterial?.diffuse.contents as? UIColor, UIColor.black)
        XCTAssertEqual(pane.geometry?.firstMaterial?.transparency, 1)
        // Avec son image de couleur : translucide, mais bien visible.
        guard let tinted = SimModel(data: file(Recipe(flags: UInt32(SimModel.glassFlag), opacity: 89)))?.node().childNodes.first else {
            return XCTFail("un morceau translucide")
        }
        XCTAssertEqual(tinted.opacity, CGFloat(SimModel.tintedGlass), accuracy: 1e-5)
        XCTAssertTrue(tinted.geometry?.firstMaterial?.diffuse.contents is UIImage)
    }

    func testMaterialsFollowTheFile() {
        let image = UIImage(data: picture())
        var paint = SimModel.Paint(tint: SIMD4<Float>(0.9, 0.8, 0.7, 0.35), roughness: 0.2, metalness: 0, glow: .zero,
                                   color: nil, normal: nil, settings: nil, glass: true, roughMap: false, metalMap: false, occlusionMap: false)
        // Du verre clair : il ne voile pas ce qui est derrière lui. Sa transparence n'est pas celle de la matière
        // (elle n'était pas prise en compte) mais celle de son nœud.
        let glass = SimModel.skin(paint, pictures: [image])
        XCTAssertEqual(glass.transparency, 1)
        XCTAssertTrue(glass.isDoubleSided)
        XCTAssertFalse(glass.writesToDepthBuffer)
        XCTAssertEqual(glass.diffuse.contents as? UIColor, UIColor.black, "sans image : il ne diffuse rien")
        XCTAssertFalse(glass.normal.contents is UIImage, "pas d'image de relief")
        XCTAssertEqual(SimModel.opacity(paint, pictured: false), SimModel.clearGlass, "jamais plus opaque que permis")
        XCTAssertLessThan(SimModel.clearGlass, 0.35)
        paint.tint.w = 0.12
        XCTAssertEqual(SimModel.opacity(paint, pictured: false), 0.12, accuracy: 1e-6)
        // Une matière translucide qui a son image garde sa couleur, et reste assez opaque pour se voir.
        paint.tint.w = 0.35
        paint.color = 0
        let blade = SimModel.skin(paint, pictures: [image])
        XCTAssertTrue(blade.diffuse.contents is UIImage)
        XCTAssertFalse(blade.writesToDepthBuffer)
        XCTAssertEqual(SimModel.opacity(paint, pictured: true), SimModel.tintedGlass)
        paint.tint.w = 0.9
        XCTAssertEqual(SimModel.opacity(paint, pictured: true), 0.9, accuracy: 1e-6)
        paint.tint.w = 0.35
        // Sans verre, la teinte du fichier sert de couleur.
        paint.glass = false
        paint.color = nil
        XCTAssertNotEqual(SimModel.skin(paint, pictures: [image]).diffuse.contents as? UIColor, UIColor.black)
        // Les lampes de l'objet restent douces : celle de derrière plus faible que celle de devant.
        XCTAssertGreaterThan(SimReady.lampUnits.back, 0)
        XCTAssertLessThan(SimReady.lampUnits.back, SimReady.lampUnits.front)
        XCTAssertLessThanOrEqual(SimReady.lampUnits.front, 7)
        // Ce qui n'est pas du verre est opaque, quelle que soit la teinte du fichier.
        XCTAssertEqual(SimModel.opacity(paint, pictured: false), 1)
        XCTAssertEqual(SimModel.opacity(paint, pictured: true), 1)

        // L'image de réglages : l'occlusion dans le rouge, la rugosité dans le vert, le métal dans le bleu.
        paint = SimModel.Paint(tint: SIMD4<Float>(1, 1, 1, 1), roughness: 0.5, metalness: 1, glow: .zero,
                               color: 0, normal: 0, settings: 0, glass: false, roughMap: true, metalMap: true, occlusionMap: true)
        let metal = SimModel.skin(paint, pictures: [image])
        XCTAssertTrue(metal.diffuse.contents is UIImage)
        XCTAssertTrue(metal.normal.contents is UIImage)
        XCTAssertTrue(metal.roughness.contents is UIImage)
        XCTAssertEqual(metal.roughness.textureComponents, .green)
        XCTAssertTrue(metal.metalness.contents is UIImage)
        XCTAssertEqual(metal.metalness.textureComponents, .blue)
        XCTAssertTrue(metal.ambientOcclusion.contents is UIImage)
        XCTAssertEqual(metal.ambientOcclusion.textureComponents, .red)
        XCTAssertEqual(metal.diffuse.wrapS, .repeat)
        XCTAssertEqual(metal.transparency, 1)
        XCTAssertTrue(metal.writesToDepthBuffer)

        // Une image qui manque ne fait pas tomber l'app : la matière garde un réglage uni.
        let bare = SimModel.skin(paint, pictures: [nil])
        XCTAssertTrue(bare.diffuse.contents is UIColor)
        XCTAssertTrue(bare.roughness.contents is NSNumber)
        XCTAssertTrue(bare.metalness.contents is NSNumber)
    }

    // MARK: Les objets embarqués

    func testTheTenObjectsAreInTheApp() {
        XCTAssertEqual(SimReady.items.count, 10)
        XCTAssertEqual(Set(SimReady.items.map(\.id)).count, 10)
        for item in SimReady.items {
            guard let url = Bundle.main.url(forResource: item.id, withExtension: "simr"), let data = try? Data(contentsOf: url) else {
                XCTFail("\(item.id) : le fichier manque")
                continue
            }
            XCTAssertLessThan(data.count, 6_000_000, item.id)
            guard let model = SimModel(data: data) else {
                XCTFail("\(item.id) : le fichier est illisible")
                continue
            }
            // Posé sur le sol, pas plus haut que 1, pas plus large que le rayon permis, et il remplit l'un des deux.
            XCTAssertLessThanOrEqual(model.radius, SimModel.widest + 0.001, item.id)
            XCTAssertLessThanOrEqual(model.height, 1.001, item.id)
            XCTAssertTrue(model.height > 0.99 || model.radius > SimModel.widest - 0.005, item.id)
            XCTAssertGreaterThan(model.realHeight, 0.05, item.id)
            XCTAssertLessThan(model.realHeight, 1.5, item.id)
            XCTAssertGreaterThan(model.triangleCount, 20_000, item.id)
            XCTAssertLessThanOrEqual(model.triangleCount, 100_000, item.id)
            var low = Float.infinity, high = -Float.infinity, far: Float = 0
            for piece in model.pieces {
                piece.positions.withUnsafeBytes { raw in
                    for v in 0..<piece.vertexCount {
                        let x = raw.loadUnaligned(fromByteOffset: v * 12, as: Float.self)
                        let y = raw.loadUnaligned(fromByteOffset: v * 12 + 4, as: Float.self)
                        let z = raw.loadUnaligned(fromByteOffset: v * 12 + 8, as: Float.self)
                        low = min(low, y)
                        high = max(high, y)
                        far = max(far, (x * x + z * z).squareRoot())
                    }
                }
            }
            XCTAssertEqual(low, 0, accuracy: 0.002, item.id)
            XCTAssertEqual(high, model.height, accuracy: 0.002, item.id)
            XCTAssertEqual(far, model.radius, accuracy: 0.002, item.id)
            // Ses images se décodent, et chaque matière a de quoi se dessiner.
            XCTAssertFalse(model.images.isEmpty, item.id)
            for blob in model.images {
                let image = UIImage(data: blob)
                XCTAssertNotNil(image, item.id)
                XCTAssertLessThanOrEqual((image?.size.width ?? 0) * (image?.scale ?? 1), 2048, item.id)
            }
            XCTAssertTrue(model.paints.contains { $0.color != nil }, item.id)
            for paint in model.paints where !paint.glass {
                XCTAssertEqual(paint.tint.w, 1, accuracy: 1e-4, item.id)
            }
            for paint in model.paints where paint.glass {
                XCTAssertLessThan(paint.tint.w, 0.6, item.id)
                XCTAssertGreaterThan(paint.tint.w, 0.1, item.id)
            }
            XCTAssertNotNil(UIImage(systemName: item.symbol), "le symbole de \(item.id) existe")
            XCTAssertFalse(item.french.isEmpty || item.english.isEmpty)
        }
    }

    func testTheObjectsAreInTheGallery() {
        for item in SimReady.items {
            XCTAssertTrue(SimReady.isOne(item.id))
            XCTAssertTrue(Gallery.all.contains { $0.id == item.id && $0.symbol == item.symbol }, item.id)
            guard let object = SimReady.exhibit(item.id) else {
                XCTFail("\(item.id) : l'objet se construit")
                continue
            }
            var meshes = 0
            var lamps: [SCNLight] = []
            object.node.enumerateHierarchy { child, _ in
                if child.geometry != nil {
                    meshes += 1
                    XCTAssertNotEqual(child.categoryBitMask & Dinosaur.lampCategory, 0, "éclairé par ses lampes")
                }
                if let light = child.light { lamps.append(light) }
            }
            XCTAssertGreaterThan(meshes, 0, item.id)
            // Deux lampes à lui, qui n'éclairent ni le mur ni le sol, réglées par l'animation.
            XCTAssertEqual(lamps.count, 2, item.id)
            XCTAssertTrue(lamps.allSatisfy { $0.categoryBitMask == Dinosaur.lampCategory }, item.id)
            object.animate?(0)
            XCTAssertTrue(lamps.allSatisfy { $0.intensity > 0 }, item.id)
            XCTAssertFalse(object.still)
            XCTAssertGreaterThanOrEqual(object.reach, 0.5)
            XCTAssertGreaterThanOrEqual(object.spread, Exhibit.footprint)
            XCTAssertLessThanOrEqual(object.middle, Layout.cornerPivot + 1e-5)
            XCTAssertGreaterThan(object.middle, 0)
            XCTAssertFalse(Gallery.build(item.id).node.childNodes.isEmpty)
        }
        XCTAssertFalse(SimReady.isOne("earth"))
        XCTAssertNil(SimReady.model("earth"))
        XCTAssertNil(SimReady.exhibit("inconnu"))
        // Deux sont offerts, les autres viennent avec Fold Holo Pro.
        XCTAssertTrue(Gallery.isFree("simfan"))
        XCTAssertTrue(Gallery.isFree("simclock"))
        XCTAssertEqual(SimReady.items.filter { Gallery.isFree($0.id) }.count, 2)
    }

    // MARK: Dessinés pour de bon

    /// L'objet tel que l'app l'expose (ses lampes allumées, sa coupe posée), dessiné hors écran par SceneKit et
    /// Metal, vu de face. Rend ses pixels : rouge, vert, bleu, alpha.
    private func picture(of object: Exhibit, by renderer: SCNRenderer, at time: TimeInterval = 0) -> [UInt8] {
        let scene = SCNScene()
        scene.background.contents = UIColor.black
        scene.rootNode.addChildNode(object.node)
        let eye = SCNNode()
        eye.camera = SCNCamera()
        eye.camera?.fieldOfView = 40
        eye.camera?.zNear = 0.05
        eye.simdPosition = SIMD3<Float>(0, 0.5, 2.6)
        eye.simdLook(at: SIMD3<Float>(0, 0.45, 0))
        scene.rootNode.addChildNode(eye)
        // Un jour venu d'en haut à gauche, pour que même le casque noir se voie ; de biais, pour qu'une vitre
        // tournée vers l'œil ne le renvoie pas droit dans l'objectif.
        let day = SCNNode()
        day.light = SCNLight()
        day.light?.type = .directional
        day.light?.intensity = 1500
        day.simdLook(at: SIMD3<Float>(0.5, -0.6, -0.6))
        scene.rootNode.addChildNode(day)
        renderer.scene = scene
        renderer.pointOfView = eye
        let side = 200
        let image = renderer.snapshot(atTime: time, with: CGSize(width: side, height: side), antialiasingMode: .none)
        object.node.removeFromParentNode()
        guard let cg = image.cgImage else { return [] }
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn ? bytes : []
    }

    /// L'écart moyen entre deux images, par couleur, de 0 à 255.
    private func gap(_ a: [UInt8], _ b: [UInt8]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return .nan }
        var sum = 0
        for i in stride(from: 0, to: a.count, by: 4) {
            sum += abs(Int(a[i]) - Int(b[i])) + abs(Int(a[i + 1]) - Int(b[i + 1])) + abs(Int(a[i + 2]) - Int(b[i + 2]))
        }
        return Double(sum) / Double(a.count / 4 * 3)
    }

    /// Un objet prêt à être dessiné, comme dans la scène : sa coupe posée, ses lampes réglées pour un mètre.
    private func staged(_ id: String) -> Exhibit? {
        guard let object = SimReady.exhibit(id) else { return nil }
        _ = Reveal.install(on: object.node)
        object.gain = 1
        object.animate?(0)
        return object
    }

    /// Les morceaux de verre d'un objet : ce sont les seuls à être dessinés après les autres.
    private func panes(of object: Exhibit) -> [SCNNode] {
        var found: [SCNNode] = []
        object.node.enumerateHierarchy { child, _ in
            if child.geometry != nil, child.renderingOrder == 1 { found.append(child) }
        }
        return found
    }

    /// On voit à travers le verre, pour de bon : le réveil, la balance et la lampe dessinés avec leur verre
    /// ressemblent à ce qu'ils sont sans lui, bien plus qu'à ce qu'ils seraient si leur verre était opaque.
    /// (Sur les captures, le verre a d'abord été blanc opaque, puis noir opaque.)
    func testTheGlassLetsTheDialShow() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("pas de Metal ici") }
        let renderer = SCNRenderer(device: device, options: nil)
        for id in ["simclock", "simscale", "simlamp"] {
            guard let object = staged(id) else { XCTFail("\(id) : l'objet se construit"); continue }
            let glass = panes(of: object)
            XCTAssertFalse(glass.isEmpty, "\(id) : il a du verre")
            let clear = glass.map(\.opacity)
            XCTAssertTrue(clear.allSatisfy { $0 > 0 && $0 <= CGFloat(SimModel.clearGlass) + 1e-5 }, "\(id) : \(clear)")
            let seen = picture(of: object, by: renderer)
            for pane in glass { pane.isHidden = true }
            let bare = picture(of: object, by: renderer)
            for pane in glass { pane.isHidden = false; pane.opacity = 1 }
            let walled = picture(of: object, by: renderer)
            let light = gap(seen, bare), heavy = gap(walled, bare)
            print(String(format: "MESURE verre %@ : écart %.2f avec le verre, %.2f s'il était opaque", id, light, heavy))
            XCTAssertGreaterThan(heavy, 1, "\(id) : opaque, le verre cacherait ce qui est derrière lui")
            XCTAssertLessThan(light, heavy * 0.5, "\(id) : le verre laisse voir ce qui est derrière lui")
        }
    }

    /// Chaque objet se dessine, et le temps qu'il y faut est relevé : le lire et le construire, dessiner sa
    /// première image, puis la suivante ; et, préparé d'avance, sa première image. Aucune durée n'est exigée :
    /// elles sont écrites dans le journal des essais, sur le simulateur de la CI — ce ne sont pas celles d'un
    /// iPhone.
    func testEveryObjectIsDrawnAndTimed() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("pas de Metal ici") }
        let renderer = SCNRenderer(device: device, options: nil)
        let empty = picture(of: Exhibit(), by: renderer)
        XCTAssertFalse(empty.isEmpty, "une image vide se dessine")
        for item in SimReady.items {
            let start = CACurrentMediaTime()
            guard let object = staged(item.id) else { XCTFail("\(item.id) : l'objet se construit"); continue }
            let built = CACurrentMediaTime()
            let first = picture(of: object, by: renderer)
            let drawn = CACurrentMediaTime()
            let second = picture(of: object, by: renderer, at: 0.1)
            let again = CACurrentMediaTime()
            // Le même, préparé d'avance comme le fait l'app (SceneKit remet ses images à la carte graphique avant
            // qu'il soit exposé) : sa première image.
            guard let other = staged(item.id) else { XCTFail("\(item.id) : l'objet se construit deux fois"); continue }
            let ready = CACurrentMediaTime()
            XCTAssertTrue(renderer.prepare(other.node, shouldAbortBlock: nil), "\(item.id) : préparé")
            let warmed = CACurrentMediaTime()
            let third = picture(of: other, by: renderer)
            let shown = CACurrentMediaTime()
            XCTAssertLessThan(gap(first, third), 2, "\(item.id) : préparé ou non, la même image")
            print(String(format: "MESURE chargement %@ : construit en %.0f ms, première image en %.0f ms, la suivante en %.0f ms ; préparé en %.0f ms, sa première image en %.0f ms",
                         item.id, (built - start) * 1000, (drawn - built) * 1000, (again - drawn) * 1000,
                         (warmed - ready) * 1000, (shown - warmed) * 1000))
            // Il est à l'image : une part visible des pixels n'est plus celle du fond noir.
            var lit = 0
            for i in stride(from: 0, to: first.count, by: 4) {
                let brightest: UInt8 = max(first[i], max(first[i + 1], first[i + 2]))
                if brightest > 12 { lit += 1 }
            }
            XCTAssertGreaterThan(lit, 100, "\(item.id) : \(lit) pixels éclairés")
            XCTAssertLessThan(gap(first, second), 2, "\(item.id) : la même image deux fois de suite")
        }
    }

    func testTheCreditAndTheLicenceAreInTheApp() {
        XCTAssertTrue(SimReady.credit.contains("NVIDIA SimReady"))
        XCTAssertTrue(SimReady.credit.contains("CC BY 4.0"))
        XCTAssertTrue(SimReady.license.hasSuffix("/licenses/by/4.0/"))
        XCTAssertTrue(SimReady.source.contains("nvidia/simready-assets"))
        guard let url = Bundle.main.url(forResource: "LICENSE-SimReady", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return XCTFail("la licence est dans l'app") }
        XCTAssertTrue(text.contains("Attribution 4.0 International"))
        XCTAssertTrue(text.contains("NVIDIA"))
        XCTAssertTrue(text.contains("Modifications"), "les modifications sont signalées")
        XCTAssertTrue(text.contains("Section 3 -- License Conditions"), "le texte entier de la licence")
    }
}

/// La galerie rangée par onglets, et ses vignettes.
final class ShelfTests: XCTestCase {
    func testEveryObjectIsOnOneShelf() {
        let shelves: [Shelf] = [.objects, .space, .scenes]
        var seen: [String] = []
        for shelf in shelves {
            let items = Gallery.items(on: shelf)
            XCTAssertFalse(items.isEmpty, shelf.rawValue)
            XCTAssertTrue(items.allSatisfy { Gallery.shelf(of: $0.id) == shelf })
            seen += items.map(\.id)
        }
        XCTAssertEqual(seen.count, Gallery.all.count, "chaque objet est rangé une fois, et une seule")
        XCTAssertEqual(Set(seen), Set(Gallery.all.map(\.id)))
        // Dans un rayon, l'ordre est celui de la galerie.
        let order = Gallery.all.map(\.id)
        for shelf in Shelf.allCases {
            let places = Gallery.items(on: shelf).compactMap { order.firstIndex(of: $0.id) }
            XCTAssertEqual(places, places.sorted(), shelf.rawValue)
        }
        XCTAssertEqual(Gallery.shelf(of: "earth"), .space)
        XCTAssertEqual(Gallery.shelf(of: "simfan"), .objects)
        XCTAssertEqual(Gallery.shelf(of: Gallery.imported), .objects)
        XCTAssertEqual(Gallery.shelf(of: Twist.id), .scenes)
        XCTAssertEqual(Gallery.shelf(of: "trex"), .scenes)
    }

    func testTheFirstShelfShowsWhatIsFree() {
        let featured = Gallery.items(on: .featured)
        XCTAssertEqual(featured.count, 10, "deux rangées de cinq")
        XCTAssertTrue(featured.allSatisfy { Gallery.isFree($0.id) })
        XCTAssertEqual(featured.first?.id, Gallery.first)
        XCTAssertFalse(featured.contains { $0.id == TestCube.id }, "le cube de test est un instrument")
        XCTAssertTrue(featured.contains { $0.id == "simfan" })
        XCTAssertEqual(Set(Shelf.allCases.map(\.name)).count, Shelf.allCases.count)
        XCTAssertFalse(Shelf.allCases.contains { $0.name.isEmpty })
        XCTAssertEqual(Shelf(rawValue: "objects"), .objects)
    }

    func testVignettesAndTints() {
        for item in SimReady.items {
            guard let picture = Vignette.image(item.id) else {
                XCTFail("\(item.id) : la vignette manque")
                continue
            }
            XCTAssertEqual(picture.size.width, picture.size.height, item.id)
            XCTAssertGreaterThanOrEqual(picture.size.width * picture.scale, 150, item.id)
            XCTAssertTrue(Vignette.image(item.id) === picture, "lue une seule fois")
        }
        XCTAssertNil(Vignette.image("inconnu"))
        XCTAssertNil(Vignette.image("inconnu"), "une absence est retenue aussi")
        // La couleur d'un objet est celle de sa carte ; la pochette, qui n'a pas de carte, a la sienne.
        XCTAssertEqual(Cards.tint(of: "earth"), Cards.all.first { $0.id == "earth" }?.tint)
        XCTAssertEqual(Cards.tint(of: "earth"), 0x2E86FF)
        XCTAssertEqual(Cards.tint(of: CardPack.id), 0x7A5CFF)
        XCTAssertGreaterThan(DotField.pitch, 0)
    }
}
