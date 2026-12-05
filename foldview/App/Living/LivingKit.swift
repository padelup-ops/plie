import CoreGraphics
import Foundation
import UIKit
import simd

/// Les petites aides de la pièce vivante : un hasard qui se répète, des couleurs qu'on mélange, des taches douces.
enum LivingKit {
    /// Un hasard toujours pareil d'un lancement à l'autre : les nuages et les étoiles ne changent pas de place.
    struct Dice {
        var seed: UInt64

        /// De 0 à 1.
        mutating func next() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) % 10_000) / 10_000
        }
    }

    /// Une couleur en rouge, vert, bleu de 0 à 1.
    static func rgb(_ hex: UInt32) -> SIMD3<Float> {
        let r = Float((hex >> 16) & 0xFF) / 255
        let g = Float((hex >> 8) & 0xFF) / 255
        let b = Float(hex & 0xFF) / 255
        return SIMD3<Float>(r, g, b)
    }

    static func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ k: Float) -> SIMD3<Float> {
        let t = max(0, min(1, k))
        return a + (b - a) * t
    }

    static func color(_ v: SIMD3<Float>, alpha: CGFloat = 1) -> UIColor {
        let r = CGFloat(max(0, min(1, v.x)))
        let g = CGFloat(max(0, min(1, v.y)))
        let b = CGFloat(max(0, min(1, v.z)))
        return UIColor(red: r, green: g, blue: b, alpha: alpha)
    }

    static func clamp(_ x: Float) -> Float { max(0, min(1, x)) }

    /// Une tache ronde aux bords fondus. `core` : la part du rayon qui reste pleine (0 : tout en fondu).
    static func softDot(_ c: CGContext, at point: CGPoint, radius: CGFloat, color: UIColor, core: CGFloat = 0) {
        guard radius > 0 else { return }
        let clear = color.withAlphaComponent(0)
        let colors = [color.cgColor, color.cgColor, clear.cgColor] as CFArray
        let stops: [CGFloat] = [0, max(0, min(0.99, core)), 1]
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: stops) else { return }
        c.drawRadialGradient(gradient, startCenter: point, startRadius: 0, endCenter: point, endRadius: radius, options: [])
    }

    /// Un dégradé droit, du haut (`top`) vers le bas (`bottom`) du rectangle.
    static func fade(_ c: CGContext, in rect: CGRect, top: UIColor, bottom: UIColor) {
        let colors = [top.cgColor, bottom.cgColor] as CFArray
        let stops: [CGFloat] = [0, 1]
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: stops) else { return }
        c.saveGState()
        c.clip(to: rect)
        c.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
        c.restoreGState()
    }

    /// Un texte sur une ligne, réduit s'il le faut pour tenir dans `width`.
    static func line(_ text: String, font name: String, size: CGFloat, color: UIColor, width: CGFloat) -> NSAttributedString {
        let base: UIFont = UIFont(name: name, size: size) ?? UIFont.systemFont(ofSize: size, weight: .bold)
        let first = NSAttributedString(string: text, attributes: [.font: base, .foregroundColor: color])
        let measured: CGFloat = first.size().width
        guard measured > width, measured > 0 else { return first }
        let smaller: UIFont = base.withSize(max(8, size * width / measured))
        return NSAttributedString(string: text, attributes: [.font: smaller, .foregroundColor: color])
    }
}
