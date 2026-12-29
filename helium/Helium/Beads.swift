import SwiftUI
import UIKit

// Les billes de la composition : une petite image par couleur, dessinée une fois, posée autant de fois qu'il faut.

enum BeadLook {
    static let colors: [(Double, Double, Double)] = [(0.90, 0.235, 0.20), (0.97, 0.815, 0.27), (0.20, 0.45, 0.93), (0.28, 0.72, 0.42)]
    static func color(_ i: Int) -> Color { let c = colors[i % colors.count]; return Color(red: c.0, green: c.1, blue: c.2) }

    static let images: [UIImage] = colors.map { c in
        let side = 24.0
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            let g = ctx.cgContext
            let space = CGColorSpaceCreateDeviceRGB()
            func shade(_ k: Double, _ w: Double = 0, _ a: Double = 1) -> CGColor {
                UIColor(red: c.0 * k * (1 - w) + w, green: c.1 * k * (1 - w) + w, blue: c.2 * k * (1 - w) + w, alpha: a).cgColor
            }
            let rect = CGRect(x: 1, y: 1, width: side - 2, height: side - 2)
            g.saveGState()
            g.addEllipse(in: rect)
            g.clip()
            let body = CGGradient(colorsSpace: space, colors: [shade(1, 0.22), shade(1, 0.04), shade(0.90), shade(0.66)] as CFArray, locations: [0, 0.42, 0.74, 1])!
            g.drawRadialGradient(body, startCenter: CGPoint(x: side * 0.40, y: side * 0.34), startRadius: 0,
                                 endCenter: CGPoint(x: side * 0.5, y: side * 0.5), endRadius: side * 0.54, options: .drawsAfterEndLocation)
            let spark = CGGradient(colorsSpace: space, colors: [UIColor(white: 1, alpha: 0.75).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0, 1])!
            g.drawRadialGradient(spark, startCenter: CGPoint(x: side * 0.36, y: side * 0.28), startRadius: 0,
                                 endCenter: CGPoint(x: side * 0.36, y: side * 0.28), endRadius: side * 0.17, options: [])
            g.restoreGState()
        }
    }
}

struct BeadDot: View {
    var index: Int
    var size: CGFloat = 11
    var body: some View {
        Image(uiImage: BeadLook.images[index % BeadLook.images.count]).resizable().frame(width: size, height: size).accessibilityHidden(true)
    }
}
