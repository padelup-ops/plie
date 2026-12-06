#if DEBUG
import SwiftUI
import UIKit

// MARK: - Mode démo (simulateur)
//
// Le simulateur n'a pas de caméra. Lancée avec `-demo YES`, l'app remplit le différé avec des images dessinées :
// un personnage qui fait des flexions et un chrono, pour vérifier à l'œil que l'écran montre bien le passé.
//   -shot mirror|loop|frozen|wheel|grid|paywall|settings   l'écran à montrer, une fois le différé lancé
//   -unlockAll YES                                    Rewind Mirror Pro débloqué
// Rien de tout cela n'est compilé dans la version de l'App Store.

final class DemoFeed {
    static let shared = DemoFeed()
    static let isOn = UserDefaults.standard.bool(forKey: "demo")
    static let unlockAll = UserDefaults.standard.bool(forKey: "unlockAll")
    static var route: String { UserDefaults.standard.string(forKey: "shot") ?? "mirror" }

    private let queue = DispatchQueue(label: "app.dejavu.demo")
    private var timer: DispatchSourceTimer?
    private let origin = CACurrentMediaTime()
    private var liveLayers: [WeakLayer] = []

    private struct WeakLayer {
        weak var layer: CALayer?
    }

    /// Le direct de la console : la dernière image dessinée. Sur le fil principal.
    func attachLive(_ layer: CALayer) {
        liveLayers.removeAll { $0.layer == nil || $0.layer === layer }
        liveLayers.append(WeakLayer(layer: layer))
    }

    func start(store: FrameStore) {
        guard timer == nil else { return }
        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now(), repeating: 1.0 / 30.0)
        source.setEventHandler { [weak self] in
            guard let self else { return }
            let now = CACurrentMediaTime()
            let image = DemoFeed.draw(elapsed: now - self.origin)
            guard let data = image.jpegData(compressionQuality: 0.6) else { return }
            store.append(StoredFrame(time: now, jpeg: data))
            let cgImage = image.cgImage
            DispatchQueue.main.async {
                for live in self.liveLayers {
                    live.layer?.contents = cgImage
                }
            }
        }
        source.resume()
        timer = source
    }

    /// Une salle, un personnage qui fait une flexion toutes les trois secondes, et le temps écoulé en gros.
    private static func draw(elapsed: Double) -> UIImage {
        let size = CGSize(width: 720, height: 1280)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            UIColor(red: 0.16, green: 0.19, blue: 0.24, alpha: 1).setFill()
            cg.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.10, green: 0.12, blue: 0.15, alpha: 1).setFill()
            cg.fill(CGRect(x: 0, y: 980, width: size.width, height: 300))

            // La flexion : 0 debout, 1 accroupi.
            let squat = (1 - cos(elapsed * 2 * .pi / 3)) / 2
            let hip = 620 + 190 * squat
            let skin = UIColor(red: 1.0, green: 0.78, blue: 0.55, alpha: 1)
            let shirt = UIColor(red: 0.30, green: 0.62, blue: 1.0, alpha: 1)
            // Jambes
            UIColor(red: 0.20, green: 0.22, blue: 0.30, alpha: 1).setStroke()
            cg.setLineWidth(46)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            for side in [-1.0, 1.0] {
                cg.move(to: CGPoint(x: 360 + side * 40, y: hip))
                cg.addLine(to: CGPoint(x: 360 + side * (70 + 90 * squat), y: (hip + 980) / 2))
                cg.addLine(to: CGPoint(x: 360 + side * 75, y: 980))
                cg.strokePath()
            }
            // Buste et bras tendus devant quand on descend
            shirt.setFill()
            UIBezierPath(roundedRect: CGRect(x: 280, y: hip - 300, width: 160, height: 320), cornerRadius: 60).fill()
            skin.setStroke()
            cg.setLineWidth(34)
            for side in [-1.0, 1.0] {
                cg.move(to: CGPoint(x: 360 + side * 80, y: hip - 250))
                cg.addLine(to: CGPoint(x: 360 + side * (150 + 60 * squat), y: hip - 250 + 180 * (1 - squat)))
                cg.strokePath()
            }
            skin.setFill()
            cg.fillEllipse(in: CGRect(x: 295, y: hip - 450, width: 130, height: 130))

            // Le chrono, pour lire le différé sur une capture.
            let text = String(format: "%04.1f s", elapsed.truncatingRemainder(dividingBy: 100))
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedDigitSystemFont(ofSize: 56, weight: .heavy),
                .foregroundColor: UIColor.white
            ]
            (text as NSString).draw(at: CGPoint(x: 20, y: 560), withAttributes: attributes)
        }
    }
}

/// Le « direct » du mode démo, à la place de l'aperçu de la caméra.
struct DemoLiveView: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        view.clipsToBounds = true
        view.layer.contentsGravity = .resizeAspectFill
        DemoFeed.shared.attachLive(view.layer)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}
#endif
