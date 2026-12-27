import UIKit

/// Les pictogrammes de la liste des techniques : les mains du geste et l'effet qu'il déclenche.
/// Le fond reste transparent ; ils sont faits pour être posés sur l'encre de la liste.
enum Pictos {
    /// Dessine le pictogramme de la technique `id` dans `g`, dans un carré de `size` points
    /// dont l'origine est en haut à gauche, y vers le bas (ce que fournit UIGraphicsImageRenderer).
    static func draw(_ id: String, in g: CGContext, size: CGFloat) {
        guard size > 0, let tint = tints[id] else { return }
        let main = tint.cgColor
        g.saveGState()
        defer { g.restoreGState() }
        // Tout est dessiné dans un carré de 112 unités : on met le contexte à l'échelle une seule fois.
        g.scaleBy(x: size / extent, y: size / extent)
        // Le rayon sort du carré : on le rogne au bord, pour ne pas déborder chez l'appelant.
        g.clip(to: CGRect(x: 0, y: 0, width: extent, height: extent))
        // On repart d'un état neuf, quel que soit celui du contexte reçu.
        g.beginPath()
        g.setAlpha(1)
        g.setLineWidth(1)
        g.setLineCap(.butt)
        g.setLineJoin(.miter)
        g.setMiterLimit(10)

        switch id {
        case "wave":
            hand(g, 27, 64, 19, 82, Curl.cup, side: 1, roll: -30)
            hand(g, 85, 64, 19, -82, Curl.cup, side: -1, roll: 30)
            orb(g, 56, 60, 22, tint)

        case "orb":
            hand(g, 52, 84, 25, 84, Curl.open, side: -1, roll: 55)
            orb(g, 58, 44, 30, tint)

        case "fusion":
            hand(g, 24, 92, 15, -84, Curl.open, side: 1, roll: -55)
            hand(g, 88, 92, 15, 84, Curl.open, side: -1, roll: 55)
            // Les deux énergies de départ gardent leur couleur, quelle que soit celle de la technique.
            orb(g, 22, 62, 20, Energy.azur)
            orb(g, 90, 62, 20, Energy.rouge)
            orb(g, 56, 30, 26, tint)

        case "fist":
            hand(g, 56, 66, 27, 0, Curl.fist)
            zig(g, [pt(20, 18), pt(34, 30), pt(24, 36), pt(40, 50)], main)
            zig(g, [pt(94, 14), pt(80, 28), pt(90, 34), pt(76, 46)], main)
            zig(g, [pt(98, 70), pt(86, 78), pt(96, 86), pt(84, 98)], main)

        case "ray":
            let p = hand(g, 40, 78, 23, 38, Curl.point)
            // Le rayon prolonge l'index : de sa jointure (5) vers le bout du doigt (8).
            let dx = p[8].x - p[5].x, dy = p[8].y - p[5].y
            let length = (dx * dx + dy * dy).squareRoot()
            let from = pt(p[8].x + dx / length * 6, p[8].y + dy / length * 6)
            let to = pt(p[8].x + dx / length * 80, p[8].y + dy / length * 80)
            g.setLineCap(.round)
            // Un trait large et coloré, puis un filet blanc par-dessus : Core Graphics oublie le chemin
            // après chaque tracé, il faut le refaire.
            let passes: [(CGColor, CGFloat)] = [(main, 6), (white, 2)]
            for (color, width) in passes {
                g.setStrokeColor(color)
                g.setLineWidth(width)
                g.beginPath()
                g.move(to: from)
                g.addLine(to: to)
                g.strokePath()
            }

        case "aura":
            g.setFillColor(main)
            flame(g, x: 36, base: 62, height: 34, half: 11, belly: 13)
            flame(g, x: 56, base: 62, height: 52, half: 11, belly: 13)
            flame(g, x: 76, base: 62, height: 34, half: 11, belly: 13)
            hand(g, 26, 84, 17, 0, Curl.fist)
            hand(g, 86, 84, 17, 0, Curl.fist, side: -1)

        case "sun":
            orb(g, 56, 38, 36, tint)
            hand(g, 24, 88, 15, -14, Curl.open)
            hand(g, 88, 88, 15, 14, Curl.open, side: -1)

        case "breath":
            // Une tête de profil, le poing devant la bouche, le feu qui en sort.
            g.setFillColor(main)
            g.beginPath()
            g.move(to: pt(58, 50))
            g.addQuadCurve(to: pt(106, 30), control: pt(80, 22))
            g.addQuadCurve(to: pt(108, 50), control: pt(92, 42))
            g.addQuadCurve(to: pt(106, 72), control: pt(92, 58))
            g.addQuadCurve(to: pt(58, 50), control: pt(80, 78))
            g.fillPath()
            g.setFillColor(paper)
            g.fillEllipse(in: circle(22, 38, 17))
            hand(g, 46, 56, 15, -80, Curl.tube)

        case "shield":
            g.setStrokeColor(main)
            g.setLineWidth(3)
            g.setLineJoin(.round)
            for center in [pt(56, 34), pt(30, 49), pt(82, 49), pt(56, 64)] {
                g.beginPath()
                for i in 0..<6 {
                    let a = CGFloat(i) / 6 * 6.2832 + 0.5236
                    let corner = pt(center.x + cos(a) * 15, center.y + sin(a) * 15)
                    if i == 0 { g.move(to: corner) } else { g.addLine(to: corner) }
                }
                g.closePath()
                g.strokePath()
            }
            // Les avant-bras croisés, devant les prismes.
            g.setStrokeColor(paper)
            g.setLineWidth(9)
            g.setLineCap(.round)
            g.beginPath()
            g.move(to: pt(30, 100))
            g.addLine(to: pt(78, 60))
            g.move(to: pt(82, 100))
            g.addLine(to: pt(34, 60))
            g.strokePath()

        case "slash":
            hand(g, 34, 84, 21, 30, Curl.two)
            g.setLineCap(.round)
            // Même principe que le rayon : deux tracés, donc deux fois le chemin.
            let passes: [(CGColor, CGFloat)] = [(main, 7), (white, 2.2)]
            for (color, width) in passes {
                g.setStrokeColor(color)
                g.setLineWidth(width)
                g.beginPath()
                // L'arc va de −1,25 à 0,35 radian par angles croissants : le petit arc, à droite.
                // Core Graphics appelle ce sens `clockwise: false`, bien qu'il tourne comme une horloge quand y descend.
                g.addArc(center: pt(46, 52), radius: 46, startAngle: -1.25, endAngle: 0.35, clockwise: false)
                g.strokePath()
            }

        case "wings":
            g.setFillColor(main)
            let sides: [CGFloat] = [-1, 1]
            for sd in sides {
                for i in 0..<5 {
                    // Cinq plumes par aile, de plus en plus courtes et tombantes.
                    let k = CGFloat(i)
                    let a = 0.2 + k * 0.36, reach = 44 - k * 5
                    let bx = 56 + sd * (10 + k * 2), by = 46 - k * 1.5 + k * k * 1.2
                    let ux = sd * cos(a), uy = sin(a) - 0.55
                    let n = (ux * ux + uy * uy).squareRoot()
                    let dx = ux / n, dy = uy / n
                    let midX = bx + dx * reach * 0.5, midY = by + dy * reach * 0.5
                    g.beginPath()
                    g.move(to: pt(bx, by))
                    g.addQuadCurve(to: pt(bx + dx * reach, by + dy * reach), control: pt(midX + dy * 7, midY - dx * 7))
                    g.addQuadCurve(to: pt(bx, by), control: pt(midX - dy * 5, midY + dx * 5))
                    g.fillPath()
                }
            }
            // La tête, puis le corps et les bras en croix.
            g.setFillColor(paper)
            g.fillEllipse(in: circle(56, 40, 9))
            g.setStrokeColor(paper)
            g.setLineWidth(8)
            g.setLineCap(.round)
            g.beginPath()
            g.move(to: pt(56, 54))
            g.addLine(to: pt(56, 92))
            g.move(to: pt(26, 62))
            g.addLine(to: pt(86, 62))
            g.strokePath()

        case "terr-nuit":
            ring(g, main)
            g.setFillColor(main)
            for star in [circle(30, 34, 3), circle(80, 28, 2.2), circle(88, 60, 3.2),
                         circle(24, 66, 2.2), circle(66, 18, 1.8), circle(42, 20, 1.6)] {
                g.fillEllipse(in: star)
            }
            hand(g, 56, 72, 21, 0, Curl.two)

        case "terr-braise":
            ring(g, main)
            g.setFillColor(main)
            flame(g, x: 30, base: 44, height: 20, half: 8, belly: 9)
            flame(g, x: 56, base: 44, height: 30, half: 8, belly: 9)
            flame(g, x: 82, base: 44, height: 20, half: 8, belly: 9)
            hand(g, 47, 78, 17, 0, Curl.point)
            hand(g, 65, 78, 17, 0, Curl.point, side: -1)

        case "terr-abysse":
            ring(g, main)
            g.setLineWidth(2.5)
            for bubble in [circle(28, 30, 6), circle(84, 26, 4.5), circle(86, 54, 7), circle(26, 60, 4), circle(56, 18, 3.5)] {
                g.strokeEllipse(in: bubble)
            }
            hand(g, 48, 76, 17, 0, Curl.open)
            hand(g, 64, 76, 17, 0, Curl.open, side: -1)

        case "clones":
            // Les doubles, en retrait : une tête et un buste à demi effacés.
            g.setAlpha(0.45)
            g.setFillColor(main)
            let doubles: [CGFloat] = [20, 92]
            for x in doubles {
                g.fillEllipse(in: circle(x, 30, 9))
                g.fill(CGRect(x: x - 10, y: 42, width: 20, height: 30))
            }
            g.setAlpha(1)
            hand(g, 50, 84, 19, 0, Curl.two)
            hand(g, 72, 62, 19, -90, Curl.two, side: -1)

        default:
            break
        }
    }

    /// Le pictogramme en image, gardé en mémoire par (technique, taille en points, échelle).
    static func image(for id: String, points: CGFloat = 52, scale: CGFloat = UIScreen.main.scale) -> UIImage {
        // Un moteur de rendu de taille nulle fait planter UIKit.
        guard points > 0, scale > 0 else { return UIImage() }
        let key = "\(id)|\(points)|\(scale)" as NSString
        if let known = cache.object(forKey: key) { return known }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        // Des couleurs sRGB : inutile de demander la gamme étendue, plus lourde en mémoire.
        format.preferredRange = .standard
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: points, height: points), format: format)
        let image = renderer.image { context in
            draw(id, in: context.cgContext, size: points)
        }
        cache.setObject(image, forKey: key)
        return image
    }

    private static let cache = NSCache<NSString, UIImage>()

    // MARK: - Couleurs

    private struct RGB {
        let r: CGFloat, g: CGFloat, b: CGFloat

        init(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) {
            self.r = r / 255
            self.g = g / 255
            self.b = b / 255
        }

        var cgColor: CGColor { UIColor(red: r, green: g, blue: b, alpha: 1).cgColor }
    }

    /// La couleur principale de chaque énergie.
    private enum Energy {
        static let azur = RGB(70, 200, 255)
        static let jade = RGB(90, 255, 190)
        static let violet = RGB(205, 130, 255)
        static let rose = RGB(255, 110, 170)
        static let or = RGB(255, 215, 90)
        static let braise = RGB(255, 160, 60)
        static let rouge = RGB(255, 95, 85)
        static let foudre = RGB(185, 230, 255)
        static let glace = RGB(160, 245, 255)
        static let nacre = RGB(255, 240, 205)
        static let nuit = RGB(150, 165, 255)
        static let abysse = RGB(90, 230, 235)
        static let ombre = RGB(215, 225, 245)
    }

    /// L'énergie de chaque technique.
    private static let tints: [String: RGB] = [
        "wave": Energy.azur,
        "orb": Energy.azur,
        "fusion": Energy.violet,
        "fist": Energy.foudre,
        "ray": Energy.rose,
        "aura": Energy.or,
        "sun": Energy.braise,
        "breath": Energy.braise,
        "shield": Energy.jade,
        "slash": Energy.glace,
        "wings": Energy.nacre,
        "terr-nuit": Energy.nuit,
        "terr-braise": Energy.braise,
        "terr-abysse": Energy.abysse,
        "clones": Energy.ombre,
    ]

    /// Le papier : la couleur des mains et des silhouettes.
    private static let paper = RGB(243, 239, 230).cgColor
    private static let white = RGB(255, 255, 255).cgColor

    // MARK: - Formes

    /// Côté du carré dans lequel les dessins sont décrits.
    private static let extent: CGFloat = 112

    private static func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// Le carré qui entoure un cercle : les cercles entiers passent par les ellipses de Core Graphics,
    /// ce qui évite toute question de sens de parcours.
    private static func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> CGRect {
        CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
    }

    /// Boule d'énergie : cœur blanc, couleur de l'énergie, bord qui s'éteint.
    private static func orb(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ c: RGB) {
        let colors: [CGFloat] = [1, 1, 1, 1, c.r, c.g, c.b, 1, c.r, c.g, c.b, 0]
        let stops: [CGFloat] = [0, 0.35, 1]
        guard let gradient = CGGradient(colorSpace: CGColorSpaceCreateDeviceRGB(), colorComponents: colors,
                                        locations: stops, count: stops.count) else { return }
        let center = pt(x, y)
        // Sans option de prolongement, rien n'est peint au-delà du rayon : inutile de rogner au cercle.
        g.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    /// Éclair en zigzag.
    private static func zig(_ g: CGContext, _ points: [CGPoint], _ color: CGColor) {
        g.setStrokeColor(color)
        g.setLineWidth(4)
        g.setLineJoin(.miter)
        g.setLineCap(.round)
        g.beginPath()
        g.addLines(between: points)
        g.strokePath()
    }

    /// Flamme posée sur la ligne `base` : `half` de demi-largeur au pied, `belly` au ventre.
    private static func flame(_ g: CGContext, x: CGFloat, base: CGFloat, height: CGFloat, half: CGFloat, belly: CGFloat) {
        g.beginPath()
        g.move(to: pt(x - half, base))
        g.addQuadCurve(to: pt(x, base - height), control: pt(x - belly, base - height * 0.5))
        g.addQuadCurve(to: pt(x + half, base), control: pt(x + belly, base - height * 0.5))
        g.closePath()
        g.fillPath()
    }

    /// Le cercle d'un territoire.
    private static func ring(_ g: CGContext, _ color: CGColor) {
        g.setStrokeColor(color)
        g.setLineWidth(3)
        g.strokeEllipse(in: circle(56, 50, 40))
    }

    // MARK: - Main

    /// Flexion des doigts, pouce d'abord : 0 tendu, 1 replié.
    private enum Curl {
        static let open: [CGFloat] = [0, 0, 0, 0, 0]
        static let fist: [CGFloat] = [1, 1, 1, 1, 1]
        static let point: [CGFloat] = [1, 0, 1, 1, 1]
        static let cup: [CGFloat] = [0.1, 0.3, 0.3, 0.3, 0.3]
        static let two: [CGFloat] = [1, 0, 0, 1, 1]
        static let tube: [CGFloat] = [0.6, 0.8, 0.8, 0.85, 0.85]
    }

    private struct Finger {
        let baseX: CGFloat, baseY: CGFloat
        /// Écartement, en degrés.
        let splay: CGFloat
        let bones: [CGFloat]
    }

    /// Un point de la main avant projection : x vers le pouce, y vers les doigts, z vers la paume.
    private struct Joint {
        var x: CGFloat, y: CGFloat, z: CGFloat
    }

    // Base des doigts et longueur des phalanges, de l'index à l'auriculaire,
    // en prenant pour unité la distance du poignet à la jointure du majeur.
    private static let fingers: [Finger] = [
        Finger(baseX: 0.27, baseY: 0.95, splay: 7, bones: [0.42, 0.26, 0.22]),
        Finger(baseX: 0.0, baseY: 1.0, splay: 0, bones: [0.46, 0.29, 0.23]),
        Finger(baseX: -0.23, baseY: 0.93, splay: -7, bones: [0.42, 0.27, 0.22]),
        Finger(baseX: -0.44, baseY: 0.8, splay: -15, bones: [0.33, 0.2, 0.19]),
    ]
    private static let thumbOpen: [Joint] = [
        Joint(x: 0.3, y: 0.2, z: 0.05), Joint(x: 0.55, y: 0.42, z: 0.08), Joint(x: 0.72, y: 0.62, z: 0.08), Joint(x: 0.84, y: 0.8, z: 0.08),
    ]
    private static let thumbShut: [Joint] = [
        Joint(x: 0.28, y: 0.22, z: 0.1), Joint(x: 0.42, y: 0.48, z: 0.25), Joint(x: 0.3, y: 0.68, z: 0.36), Joint(x: 0.1, y: 0.78, z: 0.38),
    ]
    /// De combien chaque phalange plie, en radians, quand le doigt est replié.
    private static let bends: [CGFloat] = [1.45, 1.75, 1.2]

    // Le contour de la paume et les cinq doigts, par numéro de point.
    private static let palm = [0, 1, 2, 5, 9, 13, 17]
    private static let chains = [[1, 2, 3, 4], [5, 6, 7, 8], [9, 10, 11, 12], [13, 14, 15, 16], [17, 18, 19, 20]]

    /// Les 21 points d'une main, dans l'ordre habituel du suivi des mains (poignet, pouce, index… auriculaire).
    /// `x`, `y` : centre de la paume ; `rot` et `roll` en degrés ; `side` : +1, ou −1 pour l'autre main.
    private static func landmarks(x: CGFloat, y: CGFloat, size: CGFloat, rot: CGFloat, roll: CGFloat,
                                  curl: [CGFloat], side: CGFloat) -> [CGPoint] {
        let rad = CGFloat.pi / 180
        var local = [Joint(x: 0, y: 0, z: 0)]
        let k = curl[0]
        for i in 0..<4 {
            let a = thumbOpen[i], b = thumbShut[i]
            local.append(Joint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k, z: a.z + (b.z - a.z) * k))
        }
        for (n, finger) in fingers.enumerated() {
            let c = curl[n + 1], phi = finger.splay * rad
            var along: CGFloat = 0, depth: CGFloat = 0, bend: CGFloat = 0
            local.append(Joint(x: finger.baseX, y: finger.baseY, z: 0))
            for j in 0..<3 {
                bend += c * bends[j]
                along += finger.bones[j] * cos(bend)
                depth += finger.bones[j] * sin(bend)
                local.append(Joint(x: finger.baseX - sin(phi) * along, y: finger.baseY + cos(phi) * along, z: depth))
            }
        }
        // Roulis autour de l'axe de la main (la profondeur des doigts pliés devient de la largeur),
        // rotation dans le plan, puis y retourné puisqu'il descend à l'écran.
        let cr = cos(roll * rad), sr = sin(roll * rad), cz = cos(rot * rad), sz = sin(rot * rad)
        var flat: [CGPoint] = []
        for p in local {
            let rolled = p.x * side * cr + p.z * sr
            flat.append(pt(rolled * cz + p.y * sz, -(-rolled * sz + p.y * cz)))
        }
        // On centre sur la paume : le poignet et les quatre jointures.
        var cx: CGFloat = 0, cy: CGFloat = 0
        for i in [0, 5, 9, 13, 17] {
            cx += flat[i].x / 5
            cy += flat[i].y / 5
        }
        return flat.map { pt(x + ($0.x - cx) * size, y + ($0.y - cy) * size) }
    }

    /// Dessine une main et rend ses points, pour accrocher un effet au bout d'un doigt.
    @discardableResult
    private static func hand(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ rot: CGFloat,
                             _ curl: [CGFloat], side: CGFloat = 1, roll: CGFloat = 0) -> [CGPoint] {
        let points = landmarks(x: x, y: y, size: size, rot: rot, roll: roll, curl: curl, side: side)
        g.setFillColor(paper)
        g.setStrokeColor(paper)
        g.setLineCap(.round)
        g.setLineJoin(.round)
        g.setLineWidth(size * 0.19)
        g.beginPath()
        g.addLines(between: palm.map { points[$0] })
        g.closePath()
        // Remplie et cernée d'un seul geste : après un remplissage, le chemin n'existerait plus pour le trait.
        g.drawPath(using: .fillStroke)
        for chain in chains {
            g.beginPath()
            g.addLines(between: chain.map { points[$0] })
            g.strokePath()
        }
        return points
    }
}
