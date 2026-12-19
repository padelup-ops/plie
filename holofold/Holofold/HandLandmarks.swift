import CoreGraphics
import CoreImage
import CoreML
import CoreVideo
import Foundation
import simd

// MARK: - Les 21 points de la main (modèles de MediaPipe, sans sa bibliothèque)
//
// Un second moyen de voir la main, à l'essai à côté de Vision : les deux modèles du « Hand Landmarker » de
// MediaPipe (Google, licence Apache 2.0, voir HandModels/LICENSE-MediaPipe.txt), convertis en Core ML par
// tools/handmodel. Seuls les modèles sont repris : la bibliothèque MediaPipe, qui sait envoyer des statistiques
// d'usage à Google, n'est pas dans l'app. Tout se calcule sur l'appareil, rien n'est envoyé.
//
// Le suivi se fait comme dans MediaPipe, étape par étape (tools/handmodel/refpipe.py en est l'étalon) :
// 1. `HandPalm` cherche la paume dans l'image entière, réduite à 192 points de côté et bordée de noir. Il rend
//    2016 propositions, une par ancre : un cadre, sept points de la paume, un score ;
// 2. les propositions qui se recouvrent sont fondues en une, le poignet et la base du majeur donnent le sens de la
//    main, et un carré tourné, 2,6 fois plus grand que la paume, encadre la main entière ;
// 3. `HandPoints` lit ce carré (224 points de côté, la main redressée) et rend 21 points avec une profondeur, les
//    mêmes points « dans le monde » en mètres, et un score de présence ;
// 4. à l'image suivante, le carré vient des points eux-mêmes : la paume n'est recherchée que si la main est perdue.
//
// Un seul écart voulu avec MediaPipe Tasks 1.5 : le sens de la main à la première image y est calculé avec un
// angle cible de « 90 » pris en radians (27° de travers) ; ici c'est 90°, comme le dit son commentaire et comme
// le fait le suivi des images suivantes.
//
// Les profondeurs et les mètres sont des estimations du modèle à partir d'une seule image : rien n'y est mesuré.

/// Un carré tourné dans l'image droite, en pixels : origine en haut à gauche, y vers le bas, `rotation` en
/// radians dans le sens des aiguilles d'une montre.
struct HandRect: Equatable {
    var center: SIMD2<Float>
    var side: Float
    var rotation: Float
}

/// Une paume proposée par `HandPalm`, dans le carré de son entrée (de 0 à 1) : le cadre (x0, y0, x1, y1) et
/// sept points, dont le poignet (0) et la base du majeur (2).
struct PalmDetection: Equatable {
    var score: Float
    var box: SIMD4<Float>
    var keys: [SIMD2<Float>]
}

/// La main suivie dans une image.
struct HandLandmarks {
    /// Les 21 points, dans l'ordre de MediaPipe (0 le poignet, 4 le bout du pouce, 8 celui de l'index…) : x et y
    /// en pixels de l'image droite (origine en haut à gauche), z une profondeur estimée, à la même échelle,
    /// négative vers la caméra, comptée depuis le poignet.
    var points: [SIMD3<Float>]
    /// Les mêmes points en mètres, estimés par le modèle, autour du centre de la main.
    var world: [SIMD3<Float>]
    /// De 0 à 1 : y a-t-il bien une main dans le carré ?
    var presence: Float
    /// Le score de latéralité brut du modèle (il suppose une image en miroir) ; non utilisé pour les gestes.
    var handedness: Float
    var imageSize: SIMD2<Float>
    /// Vrai si la paume a dû être recherchée dans l'image entière (première image, ou main perdue).
    var searched: Bool
}

enum HandGeometry {
    static let palmInput = 192
    static let pointsInput = 224
    static let palmThreshold: Float = 0.5
    static let presenceThreshold: Float = 0.5

    /// Les 2016 ancres de la détection de paume : quatre couches aux pas de 8, 16, 16 et 16 pour une entrée de
    /// 192, deux ancres par case et par couche ; les couches de même pas partagent leur grille.
    static let anchors: [SIMD2<Float>] = {
        let strides = [8, 16, 16, 16]
        var out: [SIMD2<Float>] = []
        var layer = 0
        while layer < strides.count {
            var last = layer
            var perCell = 0
            while last < strides.count, strides[last] == strides[layer] {
                perCell += 2
                last += 1
            }
            let cells = Int((Float(palmInput) / Float(strides[layer])).rounded(.up))
            for y in 0..<cells {
                for x in 0..<cells {
                    for _ in 0..<perCell {
                        out.append(SIMD2<Float>((Float(x) + 0.5) / Float(cells), (Float(y) + 0.5) / Float(cells)))
                    }
                }
            }
            layer = last
        }
        return out
    }()

    /// Un angle ramené entre -π et π.
    static func normalize(_ angle: Float) -> Float {
        angle - 2 * .pi * ((angle + .pi) / (2 * .pi)).rounded(.down)
    }

    /// Les propositions de `HandPalm` dont le score passe le seuil. `boxes` : 18 valeurs par ancre (centre,
    /// largeur, hauteur, puis sept points), en points d'entrée, comptées depuis l'ancre.
    static func decode(boxes: [Float], scores: [Float], threshold: Float = palmThreshold) -> [PalmDetection] {
        let count = min(anchors.count, scores.count, boxes.count / 18)
        let unit = Float(palmInput)
        var out: [PalmDetection] = []
        for i in 0..<count {
            let raw = max(-100, min(100, scores[i]))
            let score = 1 / (1 + exp(-raw))
            guard score >= threshold else { continue }
            let at = i * 18
            let anchor = anchors[i]
            let center = SIMD2<Float>(boxes[at], boxes[at + 1]) / unit + anchor
            let half = SIMD2<Float>(boxes[at + 2], boxes[at + 3]) / unit / 2
            var keys: [SIMD2<Float>] = []
            for k in 0..<7 {
                keys.append(SIMD2<Float>(boxes[at + 4 + 2 * k], boxes[at + 5 + 2 * k]) / unit + anchor)
            }
            out.append(PalmDetection(score: score, box: SIMD4<Float>(center.x - half.x, center.y - half.y, center.x + half.x, center.y + half.y),
                                     keys: keys))
        }
        return out
    }

    /// La part commune de deux cadres, rapportée à leur réunion.
    static func overlap(_ a: SIMD4<Float>, _ b: SIMD4<Float>) -> Float {
        let w = max(0, min(a.z, b.z) - max(a.x, b.x))
        let h = max(0, min(a.w, b.w) - max(a.y, b.y))
        let inter = w * h
        let union = (a.z - a.x) * (a.w - a.y) + (b.z - b.x) * (b.w - b.y) - inter
        return union > 0 ? inter / union : 0
    }

    /// Fond les propositions qui se recouvrent à plus de 30 % : chaque groupe devient leur moyenne pondérée par
    /// le score, avec le score de la meilleure. Rendues de la plus sûre à la moins sûre.
    static func merge(_ detections: [PalmDetection]) -> [PalmDetection] {
        var left = detections.sorted { $0.score > $1.score }
        var out: [PalmDetection] = []
        while let first = left.first {
            let near = left.filter { overlap(first.box, $0.box) > 0.3 }
            left = left.filter { overlap(first.box, $0.box) <= 0.3 }
            guard !near.isEmpty else {
                // Un cadre vide ne se recouvre pas lui-même : il est gardé tel quel, pour ne pas tourner sans fin.
                out.append(first)
                left.removeFirst()
                continue
            }
            var total: Float = 0
            var box = SIMD4<Float>(repeating: 0)
            var keys = [SIMD2<Float>](repeating: .zero, count: first.keys.count)
            for d in near {
                total += d.score
                box += d.box * d.score
                for k in 0..<min(keys.count, d.keys.count) { keys[k] += d.keys[k] * d.score }
            }
            out.append(PalmDetection(score: first.score, box: box / total, keys: keys.map { $0 / total }))
        }
        return out
    }

    /// Le carré qui montre l'image entière à `HandPalm` : centré, du grand côté de l'image, donc bordé de noir.
    static func whole(_ imageSize: SIMD2<Float>) -> HandRect {
        HandRect(center: imageSize / 2, side: max(imageSize.x, imageSize.y), rotation: 0)
    }

    /// Décale un cadre le long de la main, le rend carré sur son grand côté et l'agrandit.
    static func expand(center: SIMD2<Float>, size: SIMD2<Float>, rotation: Float, scale: Float, shift: Float) -> HandRect {
        let moved = center + SIMD2<Float>(-size.y * shift * sin(rotation), size.y * shift * cos(rotation))
        return HandRect(center: moved, side: max(size.x, size.y) * scale, rotation: rotation)
    }

    /// Le carré de la main entière d'après une paume : tourné pour que le poignet soit en bas et la base du
    /// majeur en haut, remonté d'une demi-paume, 2,6 fois plus grand.
    static func rect(of palm: PalmDetection, imageSize: SIMD2<Float>) -> HandRect {
        let side = max(imageSize.x, imageSize.y)
        let offset = (SIMD2<Float>(side, side) - imageSize) / 2
        func pixels(_ p: SIMD2<Float>) -> SIMD2<Float> { p * side - offset }
        let wrist = pixels(palm.keys[0])
        let middle = pixels(palm.keys[2])
        let rotation = normalize(.pi / 2 - atan2(-(middle.y - wrist.y), middle.x - wrist.x))
        let low = pixels(SIMD2<Float>(palm.box.x, palm.box.y))
        let high = pixels(SIMD2<Float>(palm.box.z, palm.box.w))
        return expand(center: (low + high) / 2, size: high - low, rotation: rotation, scale: 2.6, shift: -0.5)
    }

    /// Le carré de l'image suivante, d'après les points de celle-ci : le poignet, le pouce et la base des doigts
    /// donnent le sens et l'étendue de la main ; le carré est remonté d'un dixième et doublé.
    static func next(_ points: [SIMD3<Float>]) -> HandRect? {
        guard points.count == 21 else { return nil }
        let sub = [0, 1, 2, 3, 5, 6, 9, 10, 13, 14, 17, 18].map { SIMD2<Float>(points[$0].x, points[$0].y) }
        let wrist = sub[0]
        let aim = ((sub[4] + sub[8]) / 2 + sub[6]) / 2
        let rotation = normalize(.pi / 2 - atan2(-(aim.y - wrist.y), aim.x - wrist.x))
        var low = sub[0]
        var high = sub[0]
        for p in sub {
            low = simd_min(low, p)
            high = simd_max(high, p)
        }
        let middle = (low + high) / 2
        // L'étendue de la main redressée.
        let c = cos(-rotation)
        let s = sin(-rotation)
        var turnedLow = SIMD2<Float>(repeating: .greatestFiniteMagnitude)
        var turnedHigh = SIMD2<Float>(repeating: -.greatestFiniteMagnitude)
        for p in sub {
            let r = p - middle
            let t = SIMD2<Float>(r.x * c - r.y * s, r.x * s + r.y * c)
            turnedLow = simd_min(turnedLow, t)
            turnedHigh = simd_max(turnedHigh, t)
        }
        let turnedMiddle = (turnedLow + turnedHigh) / 2
        let center = SIMD2<Float>(turnedMiddle.x * cos(rotation) - turnedMiddle.y * sin(rotation),
                                  turnedMiddle.x * sin(rotation) + turnedMiddle.y * cos(rotation)) + middle
        let rect = expand(center: center, size: turnedHigh - turnedLow, rotation: rotation, scale: 2.0, shift: -0.1)
        guard rect.side.isFinite, rect.side >= 8, rect.center.x.isFinite, rect.center.y.isFinite else { return nil }
        return rect
    }

    /// D'un point de la découpe (`size` points de côté, origine en haut à gauche) vers l'image : les deux lignes
    /// d'une matrice, x = a·u + b·v + c.
    static func matrix(_ rect: HandRect, size: Int) -> (x: SIMD3<Float>, y: SIMD3<Float>) {
        let s = rect.side / Float(size)
        let c = cos(rect.rotation)
        let si = sin(rect.rotation)
        return (SIMD3<Float>(s * c, -s * si, rect.center.x - (c - si) * rect.side / 2),
                SIMD3<Float>(s * si, s * c, rect.center.y - (si + c) * rect.side / 2))
    }

    /// La même découpe pour Core Image, dont l'origine est en bas à gauche : de l'image (haute de `imageHeight`)
    /// vers la découpe.
    static func transform(_ rect: HandRect, size: Int, imageHeight: Float) -> CGAffineTransform? {
        let m = matrix(rect, size: size)
        let a = Double(m.x.x), b = Double(m.x.y), c = Double(m.x.z)
        let d = Double(m.y.x), e = Double(m.y.y), f = Double(m.y.z)
        let det = a * e - b * d
        guard det.isFinite, abs(det) > 1e-12 else { return nil }
        let h = Double(imageHeight)
        let side = Double(size)
        return CGAffineTransform(a: e / det, b: d / det, c: b / det, d: a / det,
                                 tx: (-e * c - b * (h - f)) / det, ty: side - (d * c + a * (h - f)) / det)
    }

    /// Les sorties de `HandPoints` ramenées dans l'image : les points de la découpe passent par sa matrice, la
    /// profondeur prend l'échelle du carré, les points « monde » tournent comme lui.
    static func place(points raw: [Float], world rawWorld: [Float], rect: HandRect) -> (points: [SIMD3<Float>], world: [SIMD3<Float>])? {
        guard raw.count >= 63, rawWorld.count >= 63 else { return nil }
        let m = matrix(rect, size: pointsInput)
        let c = cos(rect.rotation)
        let s = sin(rect.rotation)
        var points: [SIMD3<Float>] = []
        var world: [SIMD3<Float>] = []
        for k in 0..<21 {
            let u = raw[3 * k], v = raw[3 * k + 1], z = raw[3 * k + 2]
            points.append(SIMD3<Float>(m.x.x * u + m.x.y * v + m.x.z, m.y.x * u + m.y.y * v + m.y.z,
                                       z / Float(pointsInput) / 0.4 * rect.side))
            let w = SIMD3<Float>(rawWorld[3 * k], rawWorld[3 * k + 1], rawWorld[3 * k + 2])
            world.append(SIMD3<Float>(w.x * c - w.y * s, w.x * s + w.y * c, w.z))
        }
        return (points, world)
    }
}

/// Fait tourner les deux modèles sur une image. Garde d'une image à l'autre le carré où est la main. À n'appeler
/// que d'un seul fil à la fois.
final class HandLandmarker {
    private let palm: MLModel
    private let hand: MLModel
    private let context: CIContext
    private let palmPixels: CVPixelBuffer
    private let handPixels: CVPixelBuffer
    private var roi: HandRect?

    /// Rien si les modèles ne sont pas dans le paquet de l'app ou ne se chargent pas.
    init?(bundle: Bundle = .main, units: MLComputeUnits = .all) {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = units
        guard let palmURL = bundle.url(forResource: "HandPalm", withExtension: "mlmodelc"),
              let handURL = bundle.url(forResource: "HandPoints", withExtension: "mlmodelc"),
              let palm = try? MLModel(contentsOf: palmURL, configuration: configuration),
              let hand = try? MLModel(contentsOf: handURL, configuration: configuration),
              let palmPixels = HandLandmarker.buffer(HandGeometry.palmInput),
              let handPixels = HandLandmarker.buffer(HandGeometry.pointsInput) else { return nil }
        self.palm = palm
        self.hand = hand
        self.palmPixels = palmPixels
        self.handPixels = handPixels
        // Pas de conversion de couleur : les modèles lisent les valeurs de l'image telles quelles.
        context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
    }

    /// Oublie la main suivie : la prochaine image repart de la recherche de la paume.
    func reset() {
        roi = nil
    }

    /// La main dans cette image (remise droite), ou rien.
    func track(_ source: CIImage) -> HandLandmarks? {
        let extent = source.extent
        guard !extent.isInfinite, extent.width >= 16, extent.height >= 16 else { return nil }
        let image = source.transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
        let size = SIMD2<Float>(Float(extent.width), Float(extent.height))
        if let rect = roi, var found = points(in: image, size: size, rect: rect),
           found.presence >= HandGeometry.presenceThreshold {
            found.searched = false
            roi = HandGeometry.next(found.points)
            return found
        }
        roi = nil
        guard let rect = search(image, size: size), let found = points(in: image, size: size, rect: rect),
              found.presence >= HandGeometry.presenceThreshold else { return nil }
        roi = HandGeometry.next(found.points)
        return found
    }

    /// Cherche la paume dans l'image entière et rend le carré de la main la plus sûre.
    private func search(_ image: CIImage, size: SIMD2<Float>) -> HandRect? {
        guard draw(image, rect: HandGeometry.whole(size), side: HandGeometry.palmInput, imageHeight: size.y, into: palmPixels),
              let out = run(palm, palmPixels),
              let boxes = out["boxes"], let scores = out["scores"] else { return nil }
        guard let best = HandGeometry.merge(HandGeometry.decode(boxes: boxes, scores: scores)).first else { return nil }
        let rect = HandGeometry.rect(of: best, imageSize: size)
        guard rect.side.isFinite, rect.side >= 8, rect.center.x.isFinite, rect.center.y.isFinite else { return nil }
        return rect
    }

    private func points(in image: CIImage, size: SIMD2<Float>, rect: HandRect) -> HandLandmarks? {
        guard draw(image, rect: rect, side: HandGeometry.pointsInput, imageHeight: size.y, into: handPixels),
              let out = run(hand, handPixels),
              let raw = out["points"], let world = out["world"],
              let presence = out["presence"]?.first, let handedness = out["handedness"]?.first,
              let placed = HandGeometry.place(points: raw, world: world, rect: rect) else { return nil }
        return HandLandmarks(points: placed.points, world: placed.world, presence: presence, handedness: handedness,
                             imageSize: size, searched: true)
    }

    /// Dessine le carré de l'image dans l'entrée d'un modèle, noir là où le carré sort de l'image.
    private func draw(_ image: CIImage, rect: HandRect, side: Int, imageHeight: Float, into pixels: CVPixelBuffer) -> Bool {
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        guard let transform = HandGeometry.transform(rect, size: side, imageHeight: imageHeight) else { return false }
        let cut = image.transformed(by: transform).cropped(to: bounds)
        let black = CIImage(color: CIColor(red: 0, green: 0, blue: 0)).cropped(to: bounds)
        context.render(cut.composited(over: black), to: pixels, bounds: bounds, colorSpace: nil)
        return true
    }

    private func run(_ model: MLModel, _ pixels: CVPixelBuffer) -> [String: [Float]]? {
        guard let input = try? MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: pixels)]),
              let output = try? model.prediction(from: input) else { return nil }
        var out: [String: [Float]] = [:]
        for name in output.featureNames {
            if let array = output.featureValue(for: name)?.multiArrayValue { out[name] = HandLandmarker.floats(array) }
        }
        return out
    }

    static func floats(_ array: MLMultiArray) -> [Float] {
        if array.dataType == .float32 {
            return array.withUnsafeBufferPointer(ofType: Float.self) { Array($0) }
        }
        return (0..<array.count).map { array[$0].floatValue }
    }

    private static func buffer(_ side: Int) -> CVPixelBuffer? {
        var made: CVPixelBuffer?
        let attributes: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [:] as [String: Any],
                                           kCVPixelBufferMetalCompatibilityKey: true]
        CVPixelBufferCreate(kCFAllocatorDefault, side, side, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &made)
        return made
    }
}
