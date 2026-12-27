import CoreGraphics
import CoreML
import CoreVideo
import Foundation
import QuartzCore
import Vision

// Le suivi : où sont les mains, le corps et la silhouette dans une image. Tout est calculé sur l'appareil avec Vision.
// Les positions sortent en fractions de l'image (x vers la droite, y vers le bas, de 0 à 1) ; c'est la boucle
// principale qui les place à l'écran.

struct Detection {
    /// Change à chaque nouvelle lecture.
    var count = 0
    /// L'instant de la lecture (horloge de `CACurrentMediaTime`).
    var time = 0.0
    /// Chaque main : 21 points, dans l'ordre poignet, pouce, index, majeur, annulaire, auriculaire.
    var hands: [[Vec]] = []
    /// Le corps : 33 points dans l'ordre attendu par le moteur de gestes, ou nil si aucun corps n'est vu.
    var pose: [PosePoint]? = nil
    var mask: MaskImage? = nil
}

final class Tracker {
    private let work = DispatchQueue(label: "com.padelup.kiai.tracker", qos: .userInitiated)
    private let lock = NSLock()
    private var busy = false
    private var current = Detection()
    private var runs = 0
    private var cost = 0.0
    private var bodyEvery = 2
    private var bodyFailures = 0
    private var maskFailures = 0
    /// La raison du dernier refus de Vision pour les mains, le corps et la silhouette, pour le compte rendu des essais.
    private(set) var handError: String?
    private(set) var bodyError: String?
    private(set) var maskError: String?

    private let handRequest: VNDetectHumanHandPoseRequest = {
        let r = VNDetectHumanHandPoseRequest()
        r.maximumHandCount = 2
        return r
    }()
    private let bodyRequest = VNDetectHumanBodyPoseRequest()
    private let maskRequest: VNGeneratePersonSegmentationRequest = {
        let r = VNGeneratePersonSegmentationRequest()
        r.qualityLevel = .balanced
        r.outputPixelFormat = kCVPixelFormatType_OneComponent8
        return r
    }()

    init() {
        #if targetEnvironment(simulator)
        // Le simulateur n'a ni puce neuronale ni carte graphique utilisable par Vision : tout se calcule sur le processeur.
        if let cpu = MLComputeDevice.allComputeDevices.first(where: { if case .cpu = $0 { return true } else { return false } }) {
            for request in [handRequest, bodyRequest, maskRequest] as [VNRequest] {
                request.setComputeDevice(cpu, for: .main)
                request.setComputeDevice(cpu, for: .postProcessing)
            }
        }
        #endif
    }

    private static let handJoints: [VNHumanHandPoseObservation.JointName] = [
        .wrist, .thumbCMC, .thumbMP, .thumbIP, .thumbTip,
        .indexMCP, .indexPIP, .indexDIP, .indexTip,
        .middleMCP, .middlePIP, .middleDIP, .middleTip,
        .ringMCP, .ringPIP, .ringDIP, .ringTip,
        .littleMCP, .littlePIP, .littleDIP, .littleTip,
    ]
    /// Pour chaque point, celui qui le précède le long du doigt (le poignet n'en a pas).
    private static let before = [0, 0, 1, 2, 3, 0, 5, 6, 7, 0, 9, 10, 11, 0, 13, 14, 15, 0, 17, 18, 19]

    func latest() -> Detection {
        lock.lock(); defer { lock.unlock() }
        return current
    }

    /// Oublie ce qui a été vu (au changement de caméra, à l'arrêt).
    func reset() {
        lock.lock()
        let n = current.count
        current = Detection()
        current.count = n + 1
        lock.unlock()
    }

    /// Pose un résultat tout fait, vu comme une lecture nouvelle (essais sans caméra).
    func place(_ found: Detection, at time: Double) {
        lock.lock()
        var next = found
        next.count = current.count + 1
        next.time = time
        current = next
        lock.unlock()
    }

    /// Une image de la caméra. Si la lecture précédente n'est pas finie, celle-ci est laissée de côté.
    func feed(_ buffer: CVPixelBuffer) {
        lock.lock()
        if busy { lock.unlock(); return }
        busy = true
        lock.unlock()
        work.async {
            let t0 = CACurrentMediaTime()
            let withBody = self.runs % self.bodyEvery == 0
            let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])
            let found = self.read(handler, body: withBody)
            let t1 = CACurrentMediaTime()
            // Quand l'appareil peine, le corps est lu moins souvent pour que les mains restent fluides.
            self.runs += 1
            let ms = (t1 - t0) * 1000
            if self.runs > 3 { self.cost = self.cost > 0 ? self.cost * 0.85 + ms * 0.15 : ms }
            self.bodyEvery = self.cost > 60 ? 6 : self.cost > 30 ? 4 : self.cost > 20 ? 3 : 2
            self.lock.lock()
            var next = found
            if !withBody { next.pose = self.current.pose; next.mask = self.current.mask }
            next.count = self.current.count + 1
            next.time = t1
            self.current = next
            self.busy = false
            self.lock.unlock()
        }
    }

    /// Lit une image fixe, corps compris (pour les essais sur des photos).
    func read(image: CGImage) -> Detection {
        read(VNImageRequestHandler(cgImage: image, orientation: .up, options: [:]), body: true)
    }

    private func read(_ handler: VNImageRequestHandler, body: Bool) -> Detection {
        var out = Detection()
        do {
            try handler.perform([handRequest])
            for obs in handRequest.results ?? [] {
                if let pts = Tracker.hand(obs) { out.hands.append(pts) }
            }
        } catch {
            // Une image illisible : pas de mains cette fois.
            handError = String(describing: error)
        }
        guard body else { return out }
        // Après trois refus de suite, Vision n'est plus sollicité que de loin en loin : il peut se remettre à répondre.
        let retry = runs % 180 == 0
        if bodyFailures < 3 || retry {
            do {
                try handler.perform([bodyRequest])
                bodyFailures = 0
                if let obs = bodyRequest.results?.first { out.pose = Tracker.body(obs) }
            } catch {
                bodyFailures += 1
                bodyError = String(describing: error)
            }
        }
        if maskFailures < 3 || retry {
            do {
                try handler.perform([maskRequest])
                maskFailures = 0
                if let buffer = maskRequest.results?.first?.pixelBuffer { out.mask = Tracker.mask(buffer) }
            } catch {
                maskFailures += 1
                maskError = String(describing: error)
            }
        }
        return out
    }

    /// Les 21 points d'une main, ou nil si elle est trop mal vue pour s'y fier.
    private static func hand(_ obs: VNHumanHandPoseObservation) -> [Vec]? {
        guard let found = try? obs.recognizedPoints(.all) else { return nil }
        var pts = [Vec](repeating: Vec(x: 0, y: 0), count: 21)
        var sure = [Bool](repeating: false, count: 21)
        var missing = 0
        for (i, joint) in handJoints.enumerated() {
            if let p = found[joint], p.confidence > 0.12 {
                pts[i] = Vec(x: Double(p.location.x), y: 1 - Double(p.location.y))
                sure[i] = true
            } else {
                missing += 1
            }
        }
        // Le poignet et la base des doigts portent toute la lecture : sans eux, pas de main.
        guard sure[0], sure[5], sure[9], sure[17], missing <= 5 else { return nil }
        // Un bout de doigt caché est presque toujours un doigt replié : on le pose sur le point qui le précède.
        for i in 1..<21 where !sure[i] { pts[i] = pts[before[i]] }
        return pts
    }

    /// Le corps vu par Vision, rangé dans l'ordre des 33 points que lit le moteur de gestes.
    private static func body(_ obs: VNHumanBodyPoseObservation) -> [PosePoint]? {
        guard let found = try? obs.recognizedPoints(.all) else { return nil }
        var out = [PosePoint](repeating: PosePoint(x: 0.5, y: 0.5, v: 0), count: 33)
        func put(_ i: Int, _ joint: VNHumanBodyPoseObservation.JointName) {
            guard let p = found[joint] else { return }
            // Vision donne une confiance souvent basse à des points pourtant justes : au-dessus de 0,2 on s'y fie.
            out[i] = PosePoint(x: Double(p.location.x), y: 1 - Double(p.location.y), v: p.confidence > 0.2 ? 1 : Double(p.confidence))
        }
        put(0, .nose); put(2, .leftEye); put(5, .rightEye); put(7, .leftEar); put(8, .rightEar)
        put(11, .leftShoulder); put(12, .rightShoulder); put(13, .leftElbow); put(14, .rightElbow)
        put(15, .leftWrist); put(16, .rightWrist); put(23, .leftHip); put(24, .rightHip)
        guard out[11].v > 0.5, out[12].v > 0.5 else { return nil }
        // La bouche n'est pas donnée : elle est sous le nez, à un quart du chemin vers la base du cou.
        if out[0].v > 0.5 {
            let neck = Vec(x: (out[11].x + out[12].x) / 2, y: (out[11].y + out[12].y) / 2)
            let mx = out[0].x + (neck.x - out[0].x) * 0.27, my = out[0].y + (neck.y - out[0].y) * 0.27
            let half = abs(out[11].x - out[12].x) * 0.06
            out[9] = PosePoint(x: mx - half, y: my, v: 1)
            out[10] = PosePoint(x: mx + half, y: my, v: 1)
        }
        return out
    }

    /// La silhouette, recopiée serrée (un octet par pixel). nil s'il n'y a personne dans l'image.
    private static func mask(_ buffer: CVPixelBuffer) -> MaskImage? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer), row = CVPixelBufferGetBytesPerRow(buffer)
        guard w > 8, h > 8, let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h)
        var seen = 0, looked = 0
        bytes.withUnsafeMutableBytes { dst in
            for y in 0..<h { memcpy(dst.baseAddress! + y * w, base + y * row, w) }
        }
        var i = 0
        while i < w * h { looked += 1; if bytes[i] > 128 { seen += 1 }; i += 7 }
        // Moins d'un centième de l'image : pas une personne, on fait comme s'il n'y avait pas de silhouette.
        guard seen * 100 >= looked else { return nil }
        return MaskImage(w: w, h: h, bytes: bytes)
    }
}
