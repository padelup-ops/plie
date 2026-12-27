#if canImport(CoreGraphics)
import CoreGraphics
import Foundation

// Le dessin du mannequin avec Core Graphics.
// Le contexte reçu a son origine en haut à gauche et y vers le bas, en pixels : c'est à l'appelant de le retourner.
// Les formes viennent de `Demo.shapes` : le dessin et la géométrie exposée ne peuvent pas diverger.

private func cgColor(_ hex: UInt32, _ alpha: Double = 1) -> CGColor {
    let c = Demo.rgb(hex)
    return CGColor(srgbRed: CGFloat(c.r), green: CGFloat(c.g), blue: CGFloat(c.b), alpha: CGFloat(alpha))
}

private func pt(_ v: Vec) -> CGPoint { CGPoint(x: v.x, y: v.y) }

private func stroke(_ g: CGContext, _ l: DemoLimb) {
    g.setLineWidth(CGFloat(l.width))
    g.beginPath()
    g.move(to: pt(l.a))
    g.addLine(to: pt(l.b))
    g.strokePath()
}

/// Une main : la paume remplie et cernée, puis chaque doigt d'un trait.
func drawHand(_ g: CGContext, _ pts: [Vec], _ color: CGColor, _ lw: Double) {
    g.setFillColor(color)
    g.setStrokeColor(color)
    g.setLineCap(.round)
    g.setLineJoin(.round)
    g.setLineWidth(CGFloat(lw))
    g.beginPath()
    for (n, i) in Demo.PALM.enumerated() {
        if n == 0 { g.move(to: pt(pts[i])) } else { g.addLine(to: pt(pts[i])) }
    }
    g.closePath()
    g.drawPath(using: .fillStroke)
    for chain in Demo.CHAINS {
        g.beginPath()
        for (n, i) in chain.enumerated() {
            if n == 0 { g.move(to: pt(pts[i])) } else { g.addLine(to: pt(pts[i])) }
        }
        g.strokePath()
    }
}

extension Demo {
    /// La tuile de la trame de points, fabriquée une fois et gardée dans `dots`.
    /// Peinte dans le repère natif de son image (y vers le haut) : posée en tuiles dans un contexte retourné,
    /// chaque point retombe aux coordonnées de `DOT_CENTRES`, y vers le bas.
    private func dotsTile() -> CGImage? {
        if let d = dots { return (d as! CGImage) }
        let n = Int(Demo.DOT_TILE)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let x = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0,
                                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        x.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: CGFloat(Demo.DOT_ALPHA)))
        let r = Demo.DOT_RADIUS
        for c in Demo.DOT_CENTRES {
            x.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        }
        x.fillPath()
        let tile = x.makeImage()
        dots = tile
        return tile
    }

    /// Une passe du mannequin d'une seule couleur, en pixels de la scène, épaissie de `grow` pixels.
    func paint(in g: CGContext, color: CGColor, grow: Double) {
        guard let s = shapes(grow) else { return }
        g.saveGState()
        g.setFillColor(color)
        g.setStrokeColor(color)
        g.setLineCap(.round)
        g.setLineJoin(.round)
        // Le torse.
        g.beginPath()
        g.move(to: pt(s.torso[0]))
        g.addQuadCurve(to: pt(s.torso[1]), control: pt(s.torsoCtrl))
        for q in s.torso[2...] { g.addLine(to: pt(q)) }
        g.closePath()
        if s.torsoStroke > 0 {
            g.setLineWidth(CGFloat(s.torsoStroke))
            g.drawPath(using: .fillStroke)
        } else {
            g.fillPath()
        }
        // Le cou et la tête.
        stroke(g, s.neck)
        g.beginPath()
        g.addEllipse(in: CGRect(x: s.headCentre.x - s.headRx, y: s.headCentre.y - s.headRy,
                                width: 2 * s.headRx, height: 2 * s.headRy))
        g.fillPath()
        // Les bras.
        for i in 0..<s.hands.count {
            stroke(g, s.upperArms[i])
            stroke(g, s.foreArms[i])
            drawHand(g, s.hands[i].pts, color, s.hands[i].width)
        }
        g.restoreGState()
    }

    /// Le fond et le mannequin, sur toute la scène W × H.
    func draw(in g: CGContext, W: Double, H: Double) {
        let bg = backdrop(W, H)
        g.saveGState()
        g.clip(to: CGRect(x: 0, y: 0, width: W, height: H))
        let colors = Demo.BG_STOPS.map { cgColor($0.rgb) } as CFArray
        let stops = Demo.BG_STOPS.map { CGFloat($0.at) }
        if let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: stops) {
            // Les couleurs se prolongent en dedans du premier cercle et au-delà du second : tout le fond est couvert.
            g.drawRadialGradient(grad, startCenter: pt(bg.centre), startRadius: CGFloat(bg.r0),
                                 endCenter: pt(bg.centre), endRadius: CGFloat(bg.r1),
                                 options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        if let tile = dotsTile() {
            g.draw(tile, in: CGRect(x: 0, y: 0, width: Demo.DOT_TILE, height: Demo.DOT_TILE), byTiling: true)
        }
        g.restoreGState()
        // Un liseré clair d'abord, le corps sombre par-dessus.
        paint(in: g, color: cgColor(Demo.OUTLINE_RGB), grow: Demo.OUTLINE_GROW)
        paint(in: g, color: cgColor(Demo.BODY_RGB), grow: 0)
    }

    /// La silhouette : le corps en blanc sur fond vide (transparent, ou noir si le contexte n'a pas d'alpha).
    /// Le contexte fait `Demo.maskSize(W, H)` pixels — la taille donnée dans `FrameInput.mask` —, retourné comme
    /// pour `draw` ; la scène W × H y est réduite.
    func drawMask(in g: CGContext, W: Double, H: Double) {
        let m = Demo.maskSize(W, H)
        g.saveGState()
        g.clear(CGRect(x: 0, y: 0, width: m.w, height: m.h))
        g.scaleBy(x: CGFloat(m.w) / CGFloat(W), y: CGFloat(m.h) / CGFloat(H))
        paint(in: g, color: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1), grow: 0)
        g.restoreGState()
    }
}
#endif
