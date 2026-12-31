import Foundation

// Le dessin : un vase grec à figures noires. Argile orange, vernis noir, quelques rehauts blancs et rouges,
// détails « incisés » (de fins traits couleur d'argile sur le noir). Rien n'est une image : tout est tracé ici.

enum Paint {
    static let clay = Ink(hex: 0xC96A30)
    static let clayLight = Ink(hex: 0xD9803F)
    static let clayDark = Ink(hex: 0xAE5420)
    static let glaze = Ink(hex: 0x18120E)
    static let white = Ink(hex: 0xF1E5CC)
    static let red = Ink(hex: 0x8A2A22)
}

/// Où tout se place à l'écran. L'écran est toujours vu couché : `long` de large, `short` de haut.
struct Layout: Equatable {
    static let ground = 0.70           // hauteur du sol, en part de l'écran depuis le haut
    static let band = 0.095            // hauteur du bandeau noir du haut
    static let maxWidth = 1.86

    let long: Double
    let short: Double
    /// Pas de charnière : la colline se lève à l'image, sous le doigt.
    let drawnHill: Bool
    /// Ce que la pente dessinée garde de la pente du jeu, et son plafond (en radians).
    var hillGain = 0.42
    var hillCap = 0.24

    /// Largeur du terrain, en petits côtés.
    var width: Double { min(long / short, Layout.maxWidth) }
    var unit: Double { short }
    /// Abscisse à l'écran du bord gauche du terrain.
    var left: Double { (long - width * short) / 2 }
    var groundY: Double { Layout.ground * short }

    /// L'inclinaison dessinée, pour une pente du jeu donnée : sans charnière, on la montre moins raide qu'elle n'est,
    /// sinon le sommet sortirait de l'écran.
    func drawnTilt(_ fold: Double) -> Double {
        drawnHill ? min(fold * hillGain, hillCap) : 0
    }

    /// Du terrain (x le long du sol, y au-dessus du sol, en petits côtés) vers les points de l'écran.
    func place(_ p: Vec, tilt: Double) -> Vec {
        let hinge = width / 2
        let d = p.x - hinge
        guard tilt > 1e-5, d > -0.05 else {
            return Vec(left + p.x * unit, groundY - p.y * unit)
        }
        // Le sol fait un coude à la charnière ; ce qui est debout dessus se redresse peu à peu en passant le coude.
        let lean = tilt * smoothstep((d + 0.05) / 0.1)
        let foot = d > 0 ? Vec(d * cos(tilt), d * sin(tilt)) : Vec(d, 0)
        let up = Vec(-sin(lean), cos(lean))
        let q = foot + up * p.y
        return Vec(left + (hinge + q.x) * unit, groundY - q.y * unit)
    }
}

/// Un texte qui monte et s'efface (les points marqués, « Surprise ! »).
struct Popup {
    var text: String
    var x: Double
    var y: Double
    var age = 0.0
    var big = false
    var color = Paint.white
}

enum Art {
    // MARK: Le fond (dessiné une fois)

    /// L'argile, son grain, la frise du bas et l'olivier : ce qui ne bouge jamais.
    static func backdrop(_ layout: Layout) -> Pen {
        var pen = Pen()
        let u = layout.unit, w = layout.long, h = layout.short
        pen.unit = u
        pen.fill(Trace.rect(0, 0, w, h), Paint.clay)

        // Le grain de la terre cuite : de grandes taches très pâles, puis des points.
        var dice = Dice(3)
        for _ in 0..<14 {
            let c = Vec(dice.range(0, w), dice.range(0.1 * h, 0.7 * h))
            let ink = dice.next() < 0.5 ? Paint.clayLight.alpha(0.16) : Paint.clayDark.alpha(0.10)
            pen.fill(Trace.ellipse(c, dice.range(0.12, 0.3) * u, dice.range(0.05, 0.12) * u), ink)
        }
        for _ in 0..<260 {
            let c = Vec(dice.range(0, w), dice.range(0.1 * h, 0.72 * h))
            let ink = dice.next() < 0.5 ? Paint.clayDark.alpha(0.22) : Paint.clayLight.alpha(0.3)
            pen.fill(Trace.circle(c, dice.range(0.0012, 0.003) * u), ink)
        }
        // Les traces du tour du potier.
        for i in 0..<9 {
            let y = (0.14 + 0.06 * Double(i) + dice.range(-0.01, 0.01)) * h
            pen.stroke(Trace.path([Vec(0, y), Vec(w, y)]), Paint.clayDark.alpha(0.07), 0.0025)
        }

        // Le sol, puis la frise de grecques entre deux filets, puis le pied du vase, tout noir.
        let g = layout.groundY
        pen.fill(Trace.rect(0, g, w, 0.013 * u), Paint.glaze)
        pen.fill(Trace.rect(0, g + 0.034 * u, w, 0.005 * u), Paint.glaze)
        pen.fill(Trace.rect(0, g + 0.118 * u, w, 0.005 * u), Paint.glaze)
        pen.fill(Trace.rect(0, g + 0.14 * u, w, h - g - 0.14 * u), Paint.glaze)
        let a = 0.0165 * u
        let top = g + 0.0575 * u
        var key = Trace()
        var x = layout.left.truncatingRemainder(dividingBy: 4 * a) - 4 * a
        key.move(Vec(x, top + 2 * a))
        while x < w + 4 * a {
            key.line(Vec(x, top))
            key.line(Vec(x + 2 * a, top))
            key.line(Vec(x + 2 * a, top + a))
            key.line(Vec(x + a, top + a))
            key.line(Vec(x + a, top + 2 * a))
            key.line(Vec(x + 4 * a, top + 2 * a))
            x += 4 * a
        }
        pen.stroke(key, Paint.glaze, 0.0068)

        olive(&pen, layout)
        return pen
    }

    /// Un olivier, à gauche, dont la ramure passe au-dessus de la plaine.
    private static func olive(_ pen: inout Pen, _ layout: Layout) {
        pen.toScreen = { layout.place($0, tilt: 0) }
        var dice = Dice(21)
        let base = Vec(World.border + 0.012, 0)
        let trunk: [(Vec, Double)] = [(base, 0.03), (Vec(0.062, 0.1), 0.024), (Vec(0.05, 0.2), 0.02), (Vec(0.075, 0.3), 0.017), (Vec(0.11, 0.37), 0.013)]
        for i in 0..<(trunk.count - 1) {
            pen.fill(Trace.limb(trunk[i].0, trunk[i].1, trunk[i + 1].0, trunk[i + 1].1), Paint.glaze)
        }
        pen.fill(Trace(polygon: [Vec(World.border, 0), Vec(0.1, 0), Vec(0.065, 0.045), Vec(World.border, 0.05)]), Paint.glaze)
        let branches: [[Vec]] = [
            [Vec(0.11, 0.37), Vec(0.2, 0.44), Vec(0.31, 0.455), Vec(0.41, 0.43)],
            [Vec(0.075, 0.3), Vec(0.15, 0.36), Vec(0.24, 0.375), Vec(0.31, 0.35)],
            [Vec(0.11, 0.37), Vec(0.13, 0.46), Vec(0.2, 0.52), Vec(0.29, 0.53)],
            [Vec(0.05, 0.2), Vec(0.045, 0.3), Vec(0.06, 0.4), Vec(0.1, 0.48)],
        ]
        for points in branches {
            pen.stroke(Trace.curve(points), Paint.glaze, 0.009)
            // Les feuilles, en épi de part et d'autre du rameau.
            for i in 1..<points.count {
                let from = points[i - 1], to = points[i]
                for k in 0..<5 {
                    let t = (Double(k) + 0.5) / 5
                    let p = from.lerp(to, t)
                    let dir = (to - from).unit
                    let side = (k % 2 == 0 ? 1.0 : -1.0)
                    let angle = atan2(dir.y, dir.x) + side * dice.range(0.5, 0.9)
                    let c = p + Vec.polar(angle, 0.024)
                    pen.push(Affine.translation(c))
                    pen.push(Affine.rotation(angle))
                    pen.fill(Trace.ellipse(.zero, 0.021, 0.0065), Paint.glaze)
                    pen.pop()
                    pen.pop()
                    if dice.next() < 0.16 {
                        pen.fill(Trace.circle(p + Vec.polar(angle + 1.6 * side, 0.016), 0.0065), Paint.red)
                    }
                }
            }
        }
        pen.toScreen = { $0 }
    }

    // MARK: La scène (redessinée à chaque image)

    static func scene(_ w: World, _ figure: Figure, _ layout: Layout, popups: [Popup]) -> Pen {
        var pen = Pen()
        let u = layout.unit
        pen.unit = u
        let tilt = layout.drawnTilt(w.fold)
        let jolt = w.shake > 0 ? Vec(sin(w.time * 71) * w.shake * 0.012 * u, cos(w.time * 53) * w.shake * 0.012 * u) : Vec.zero
        pen.toScreen = { layout.place($0, tilt: tilt) + jolt }

        // La colline dessinée (sans charnière) : un coin noir qui se lève sous le versant.
        if tilt > 0.003 {
            let far = layout.width + 0.6
            let hinge = w.hinge
            pen.toScreen = { $0 }
            let a = layout.place(Vec(hinge, 0), tilt: tilt), b = layout.place(Vec(far, 0), tilt: tilt)
            pen.fill(Trace(polygon: [a, b, Vec(b.x, layout.groundY + 0.014 * u), Vec(a.x, layout.groundY + 0.014 * u)]), Paint.glaze)
            // Un filet d'argile sous la crête, comme une incision.
            let n = Vec(sin(tilt), cos(tilt)) * (0.02 * u)
            pen.stroke(Trace.path([a + Vec(0.03 * u, 0) + n, b + n]), Paint.clay, 0.004)
            pen.toScreen = { layout.place($0, tilt: tilt) + jolt }
        }

        column(&pen, w)
        boulder(&pen, w)
        sisyphus(&pen, w, figure)
        if w.act == .dazed || (w.act == .rising && w.actTime < 0.2) { stars(&pen, w, figure) }
        bits(&pen, w)

        // Les points gagnés montent au-dessus de la chute, sans jamais passer sous le bandeau du haut.
        let placed = pen.toScreen
        pen.toScreen = { $0 }
        func spot(_ p: Popup) -> Vec {
            let t = p.age / 1.3
            return placed(Vec(p.x, p.y + 0.1 * (1 - pow(1 - min(t, 1), 3))))
        }
        let highest = popups.map { spot($0).y }.min() ?? 0
        let lower = max(0, (Layout.band + 0.075) * u - highest)
        for p in popups {
            let t = p.age / 1.3
            let fade = t < 0.7 ? 1 : max(0, 1 - (t - 0.7) / 0.3)
            let size = (p.big ? 0.062 : 0.046) * (0.7 + 0.3 * smoothstep(p.age / 0.12))
            let at = spot(p) + Vec(0, lower)
            for o in [Vec(-0.003, 0), Vec(0.003, 0), Vec(0, -0.003), Vec(0, 0.003)] {
                pen.text(p.text, at: at + o * u, size: size, Paint.glaze.alpha(fade))
            }
            pen.text(p.text, at: at, size: size, p.color.alpha(fade))
        }
        pen.toScreen = placed

        frame(&pen, layout)
        return pen
    }

    /// Les bandes noires du tour : en haut, et de chaque côté du terrain.
    private static func frame(_ pen: inout Pen, _ layout: Layout) {
        let u = layout.unit, w = layout.long, h = layout.short
        pen.toScreen = { $0 }
        pen.fill(Trace.rect(0, 0, w, Layout.band * u), Paint.glaze)
        pen.fill(Trace.rect(0, (Layout.band + 0.012) * u, w, 0.005 * u), Paint.glaze)
        let side = layout.left + World.border * u
        pen.fill(Trace.rect(0, 0, side, h), Paint.glaze)
        pen.fill(Trace.rect(w - side, 0, side, h), Paint.glaze)
        // Un filet d'argile dans chaque bande, de haut en bas.
        let inset = side - 0.012 * u
        pen.fill(Trace.rect(inset, (Layout.band + 0.03) * u, 0.004 * u, (Layout.ground - Layout.band - 0.03) * u), Paint.clay.alpha(0.9))
        pen.fill(Trace.rect(w - inset - 0.004 * u, (Layout.band + 0.03) * u, 0.004 * u, (Layout.ground - Layout.band - 0.03) * u), Paint.clay.alpha(0.9))
    }

    /// La colonne qui marque le sommet, avec sa couronne de laurier.
    private static func column(_ pen: inout Pen, _ w: World) {
        let x = w.summit + World.radius + 0.04
        let top = 0.3
        pen.fill(Trace(polygon: [Vec(x - 0.019, 0), Vec(x + 0.019, 0), Vec(x + 0.015, top), Vec(x - 0.015, top)]), Paint.glaze)
        pen.fill(Trace(polygon: [Vec(x - 0.015, top), Vec(x + 0.015, top), Vec(x + 0.028, top + 0.018), Vec(x - 0.028, top + 0.018)]), Paint.glaze)
        pen.fill(Trace.rect(x - 0.031, top + 0.018, 0.062, 0.014), Paint.glaze)
        pen.fill(Trace.rect(x - 0.027, 0, 0.054, 0.012), Paint.glaze)
        for dx in [-0.007, 0.0, 0.007] {
            pen.stroke(Trace.path([Vec(x + dx, 0.022), Vec(x + dx * 0.8, top - 0.01)]), Paint.clay, 0.0022)
        }
        // La couronne : des feuilles blanches en rond, un ruban rouge.
        let c = Vec(x, top + 0.075)
        for i in 0..<12 {
            let a = Double(i) / 12 * 2 * Double.pi + 0.26
            if i == 9 { continue }
            pen.push(Affine.translation(c + Vec.polar(a, 0.031)))
            pen.push(Affine.rotation(a + 1.15))
            pen.fill(Trace.ellipse(.zero, 0.0125, 0.0052), Paint.white)
            pen.pop()
            pen.pop()
        }
        pen.stroke(Trace.path([c + Vec(-0.012, -0.045), c + Vec(0, -0.03), c + Vec(0.012, -0.045)]), Paint.red, 0.005)
    }

    private static func boulder(_ pen: inout Pen, _ w: World) {
        let r = World.radius
        pen.push(Affine.translation(Vec(w.b, r)))
        pen.push(Affine.rotation(w.turn))
        var dice = Dice(5)
        var rim: [Vec] = []
        let n = 15
        for i in 0..<n {
            rim.append(Vec.polar(Double(i) / Double(n) * 2 * Double.pi, r * dice.range(0.985, 1.075)))
        }
        pen.fill(Trace.blob(rim), Paint.glaze)
        // Les incisions : une spirale, trois fissures, quelques éclats.
        var spiral: [Vec] = []
        for i in 0...22 {
            let a = Double(i) * 0.36
            spiral.append(Vec.polar(a + 0.8, r * (0.07 + 0.026 * a)))
        }
        pen.stroke(Trace.curve(spiral), Paint.clay, 0.0038)
        let cracks: [[Vec]] = [
            [Vec.polar(0.5, r * 0.93), Vec.polar(0.62, r * 0.74), Vec.polar(0.45, r * 0.6)],
            [Vec.polar(2.5, r * 0.93), Vec.polar(2.38, r * 0.76), Vec.polar(2.55, r * 0.64), Vec.polar(2.45, r * 0.52)],
            [Vec.polar(4.3, r * 0.93), Vec.polar(4.42, r * 0.78), Vec.polar(4.25, r * 0.66)],
            [Vec.polar(5.5, r * 0.9), Vec.polar(5.42, r * 0.76)],
        ]
        for c in cracks {
            pen.stroke(Trace.path(c), Paint.clay, 0.0032)
        }
        for a in [1.3, 3.4, 3.75, 5.0, 0.05] {
            pen.fill(Trace.circle(Vec.polar(a, r * 0.8), 0.0042), Paint.clay)
        }
        pen.pop()
        pen.pop()
    }

    // MARK: Sisyphe

    private static func sisyphus(_ pen: inout Pen, _ w: World, _ f: Figure) {
        let k = Figure.height
        // Écrasé contre le bord : aplati un instant.
        let flat = w.squash
        pen.push(Affine.translation(Vec(w.h, 0)))
        pen.push(Affine.scale(k * (1 - 0.45 * flat), k * (1 + 0.18 * flat)))
        defer {
            pen.pop()
            pen.pop()
        }

        let up = (f.chest - f.hip).unit
        let neck = f.chest + up * 0.03

        // Les morceaux du corps, de l'arrière vers l'avant.
        var parts: [Trace] = []
        parts.append(Trace.limb(f.chest, 0.045, f.elbowB, 0.036))
        parts.append(Trace.limb(f.elbowB, 0.034, f.handB, 0.026))
        parts.append(Trace.circle(f.handB, 0.034))
        parts.append(Trace.limb(f.hip, 0.07, f.kneeB, 0.047))
        parts.append(Trace.limb(f.kneeB, 0.05, f.ankleB, 0.025))
        parts.append(foot(f.ankleB, f.toeB))
        parts.append(Trace.limb(f.chest, 0.108, f.hip, 0.08))
        parts.append(Trace.limb(neck, 0.05, f.head, 0.055))
        parts.append(Trace.limb(f.hip, 0.075, f.kneeA, 0.05))
        parts.append(Trace.limb(f.kneeA, 0.054, f.ankleA, 0.026))
        parts.append(foot(f.ankleA, f.toeA))
        // Le contour d'abord (couleur d'argile : on ne le voit que là où le corps passe devant le rocher), puis le noir.
        for p in parts { pen.stroke(p, Paint.clay, 0.0045 / k) }
        for p in parts { pen.fill(p, Paint.glaze) }

        // Le pagne : blanc, ourlé de rouge.
        let across = up.normal
        let waist = f.hip + up * 0.075
        let hem = f.hip - up * 0.085
        let cloth = Trace(polygon: [waist + across * 0.088, waist - across * 0.088, hem - across * 0.11, hem + across * 0.105])
        pen.fill(cloth, Paint.white)
        pen.stroke(Trace.path([hem - across * 0.11, hem + across * 0.105]), Paint.red, 0.022)
        pen.stroke(Trace.path([waist - across * 0.088, waist + across * 0.088]), Paint.glaze, 0.012)
        for t in [-0.045, 0.0, 0.045] {
            pen.stroke(Trace.path([waist + across * t - up * 0.02, hem + across * (t * 1.2) + up * 0.02]), Paint.glaze, 0.007)
        }

        // Les incisions : le torse, la cuisse, le mollet.
        let chestLine = [f.chest + across * 0.02 - up * 0.02, f.chest - across * 0.065 - up * 0.075, f.chest - across * 0.02 - up * 0.125]
        pen.stroke(Trace.curve(chestLine), Paint.clay, 0.011)
        pen.stroke(Trace.path([f.chest - across * 0.075 - up * 0.15, f.chest - across * 0.02 - up * 0.165]), Paint.clay, 0.009)
        let thigh = f.kneeA - f.hip
        if thigh.length > 0.1 {
            let n = thigh.unit.normal
            pen.stroke(Trace.curve([f.hip + thigh * 0.45 + n * 0.012, f.hip + thigh * 0.7 + n * 0.022, f.hip + thigh * 0.92 + n * 0.008]), Paint.clay, 0.009)
        }
        let calf = f.ankleA - f.kneeA
        if calf.length > 0.1 {
            let n = calf.unit.normal
            pen.stroke(Trace.curve([f.kneeA + calf * 0.15 - n * 0.012, f.kneeA + calf * 0.4 - n * 0.026, f.kneeA + calf * 0.7 - n * 0.008]), Paint.clay, 0.009)
        }

        head(&pen, f, rage: w.rage, time: w.time)

        // Le bras du côté du spectateur, par-dessus tout.
        let arm = [Trace.limb(f.chest, 0.05, f.elbowA, 0.04), Trace.limb(f.elbowA, 0.038, f.handA, 0.028), Trace.circle(f.handA, 0.037)]
        for p in arm { pen.stroke(p, Paint.clay, 0.0045 / k) }
        for p in arm { pen.fill(p, Paint.glaze) }
        let upper = f.elbowA - f.chest
        if upper.length > 0.08 {
            let n = upper.unit.normal
            pen.stroke(Trace.curve([f.chest + upper * 0.3 + n * 0.012, f.chest + upper * 0.6 + n * 0.02, f.chest + upper * 0.88 + n * 0.006]), Paint.clay, 0.008)
        }
    }

    private static func foot(_ ankle: Vec, _ toe: Vec) -> Trace {
        let along = (toe - ankle).unit
        let n = along.normal
        let heel = ankle - along * 0.045 - n * 0.03
        return Trace(polygon: [ankle + n * 0.026, toe + n * 0.006, toe - n * 0.018, heel])
    }

    /// La tête de profil : barbe en pointe, chignon, bandeau rouge, grand œil d'amande.
    private static func head(_ pen: inout Pen, _ f: Figure, rage: Double, time: Double) {
        let r = Figure.headRadius
        pen.push(Affine.translation(f.head))
        pen.push(Affine.rotation(f.face))
        pen.push(Affine.scale(r, r))
        defer {
            pen.pop()
            pen.pop()
            pen.pop()
        }
        let skin = Paint.glaze.mixed(Paint.red, rage * 0.75)
        var shapes: [Trace] = []
        shapes.append(Trace.circle(.zero, 1))
        // Le nez et le front.
        shapes.append(Trace(polygon: [Vec(0.72, 0.52), Vec(1.02, 0.2), Vec(1.3, -0.08), Vec(0.98, -0.22), Vec(0.6, -0.3)]))
        // La barbe, en pointe vers l'avant.
        shapes.append(Trace(polygon: [Vec(0.98, -0.28), Vec(1.42, -1.12), Vec(0.55, -1.02), Vec(0.0, -0.9), Vec(0.1, -0.3)]))
        // Les cheveux sur la nuque et le chignon.
        shapes.append(Trace(polygon: [Vec(-0.5, 0.7), Vec(-1.02, 0.1), Vec(-0.98, -0.75), Vec(-0.55, -1.0), Vec(-0.2, -0.7)]))
        shapes.append(Trace.circle(Vec(-1.08, -0.38), 0.34))
        for s in shapes { pen.stroke(s, Paint.clay, 0.0045 / Figure.height / r) }
        for s in shapes { pen.fill(s, skin) }

        // Le bandeau.
        pen.stroke(Trace.curve([Vec(0.86, 0.52), Vec(0.1, 0.7), Vec(-0.6, 0.52), Vec(-1.0, 0.12)]), Paint.red.mixed(Paint.white, rage * 0.5), 0.15)
        // La limite de la barbe et des cheveux.
        pen.stroke(Trace.curve([Vec(0.86, -0.3), Vec(0.42, -0.42), Vec(0.1, -0.2), Vec(-0.08, 0.2)]), Paint.clay, 0.07)

        // L'œil.
        let eye = Vec(0.42, 0.14)
        switch f.mood {
        case 2:
            // Sonné : une croix.
            pen.stroke(Trace.path([eye + Vec(-0.17, -0.15), eye + Vec(0.17, 0.15)]), Paint.white, 0.09)
            pen.stroke(Trace.path([eye + Vec(-0.17, 0.15), eye + Vec(0.17, -0.15)]), Paint.white, 0.09)
        case 4:
            // Ravi : un arc.
            pen.stroke(Trace.curve([eye + Vec(-0.22, -0.04), eye + Vec(0, 0.14), eye + Vec(0.22, -0.04)]), Paint.white, 0.09)
        default:
            let wide = f.mood == 1 ? 1.25 : 1.0
            pen.fill(Trace.ellipse(eye, 0.27, 0.17 * wide), Paint.white)
            pen.fill(Trace.circle(eye + Vec(f.mood == 3 ? 0.1 : 0.06, f.mood == 3 ? 0.04 : 0), f.mood == 1 ? 0.07 : 0.09), Paint.glaze)
            if f.mood == 1 || f.mood == 3 {
                // Le sourcil froncé.
                pen.stroke(Trace.path([eye + Vec(-0.3, 0.36), eye + Vec(0.3, 0.2)]), Paint.white, 0.08)
            }
        }
        // La bouche, quand il crie.
        if f.shout > 0.05 {
            let open = 0.11 * f.shout
            pen.fill(Trace.ellipse(Vec(0.78, -0.47), 0.15, open + 0.03), Paint.white)
        }
        _ = time
    }

    /// Les étoiles qui tournent au-dessus de sa tête quand il est sonné.
    private static func stars(_ pen: inout Pen, _ w: World, _ f: Figure) {
        let k = Figure.height
        let c = Vec(w.h, 0) + (f.head + Vec(0, 0.2)) * k
        for i in 0..<3 {
            let a = w.time * 4 + Double(i) * 2.094
            let p = c + Vec(cos(a) * 0.048, sin(a) * 0.016 + 0.012)
            let size = 0.0125 * (0.85 + 0.25 * sin(a))
            var star: [Vec] = []
            for j in 0..<8 {
                star.append(p + Vec.polar(Double(j) * Double.pi / 4 + w.time * 2, j % 2 == 0 ? size : size * 0.4))
            }
            let trace = Trace(polygon: star)
            pen.stroke(trace, Paint.glaze, 0.005)
            pen.fill(trace, Paint.white)
        }
    }

    private static func bits(_ pen: inout Pen, _ w: World) {
        for b in w.bits {
            let t = b.age / b.life
            let p = Vec(b.x, b.y)
            switch b.kind {
            case .dust:
                pen.fill(Trace.circle(p, b.size * (0.6 + 0.9 * t)), Paint.glaze.alpha(0.85 * (1 - t)))
            case .sweat:
                var drop = Trace()
                drop.move(p + Vec(0, b.size * 1.5))
                drop.quad(p + Vec(b.size, -b.size * 0.2), p + Vec(0, -b.size))
                drop.quad(p + Vec(-b.size, -b.size * 0.2), p + Vec(0, b.size * 1.5))
                drop.close()
                pen.stroke(drop, Paint.glaze.alpha(1 - t), 0.004)
                pen.fill(drop, Paint.white.alpha(1 - t * 0.6))
            case .puff:
                pen.stroke(Trace.circle(p, b.size * (0.7 + 0.8 * t)), Paint.glaze.alpha(0.9 * (1 - t)), 0.0045)
            case .chip:
                let d = Vec.polar(b.x * 90 + b.age * 14, b.size)
                pen.fill(Trace(polygon: [p + d, p + d.normal * 0.6, p - d, p - d.normal * 0.5]), Paint.glaze.alpha(1 - t * 0.5))
            }
        }
    }
}
