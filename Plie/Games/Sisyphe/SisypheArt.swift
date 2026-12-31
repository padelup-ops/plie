import SwiftUI

// MARK: - SISYPHE : le dessin
//
// Une feuille de papier, et rien d'autre : un petit bonhomme en papier découpé pousse une boulette
// de papier rouge d'un bord à l'autre. Chacun a son ombre, posée sur la feuille.
// Tout est dessiné à la main dans un Canvas, à partir de l'état du moteur.

enum SisypheArt {
    static let page = Color(hex: 0xFFFCF6)
    static let pageShade = Color(hex: 0xF4EDDF)
    static let ink = Color(hex: 0x2A2438)
    static let red = Color(hex: 0xE0533A)
    static let redLight = Color(hex: 0xF27E63)
    static let redDark = Color(hex: 0xC2412B)
    static let redDeep = Color(hex: 0x9C2E1D)
    static let gold = Color(hex: 0xE9A821)
    static let goldDark = Color(hex: 0xC4850E)
    static let shadow = Color(hex: 0x3A2C1A)
    static let sweat = Color(hex: 0x58A6E4)
    /// La table, derrière la moitié de feuille qui se relève (iPhone sans charnière).
    static let table = Color(hex: 0x1B1824)

    /// Les repères de l'écran : la ligne (invisible) où tout est posé.
    struct Layout {
        let size: CGSize
        var w: CGFloat { size.width }
        var h: CGFloat { size.height }
        var ground: CGFloat { h * 0.62 }
        func x(_ path: Double) -> CGFloat { CGFloat(path) * w }
    }

    enum Face { case calm, effort, dizzy, happy }

    /// La pose du bonhomme. Les pieds et les mains sont donnés dans son repère :
    /// l'origine à la hanche, 1 = sa hauteur, x vers l'avant, y vers le bas.
    struct Pose {
        var hip: CGPoint
        var unit: CGFloat
        var rotation = 0.0
        var lean = 0.0
        var footA = CGPoint(x: 0.09, y: 0.34)
        var footB = CGPoint(x: -0.09, y: 0.34)
        var handA = CGPoint(x: 0.3, y: -0.2)
        var handB = CGPoint(x: 0.3, y: -0.3)
        var face = Face.calm
        /// Demi-largeur de son ombre sur la feuille (en hauteurs de bonhomme).
        var shadow: CGFloat = 0.3
    }

    // MARK: Toute la scène

    /// `hint` : une ligne d'explication, en bas de la feuille.
    static func draw(_ context: GraphicsContext, size: CGSize, picture: SisypheGame.Picture, hint: String? = nil) {
        // Pas encore de place à l'écran : rien à dessiner.
        guard size.width > 1, size.height > 1 else { return }
        let layout = Layout(size: size)
        let e = picture.engine
        drawPage(context, layout)
        var ctx = context
        if picture.shake > 0 {
            ctx.translateBy(x: 0, y: CGFloat(picture.shake * sin(e.time * 70)) * layout.h * 0.01)
        }
        let pose = heroPose(layout, e)
        drawShadows(ctx, layout, e, pose)
        drawPuffs(ctx, layout, picture.puffs, sweat: false)
        drawRock(ctx, layout, e)
        drawFigure(ctx, pose)
        drawStars(ctx, layout, e, pose)
        drawPuffs(ctx, layout, picture.puffs, sweat: true)
        if let hint {
            let text = Text(verbatim: hint)
                .font(.system(size: min(19, layout.h * 0.046), weight: .semibold, design: .rounded))
                .foregroundColor(ink.opacity(0.5))
            fitted(context, text, at: CGPoint(x: layout.w / 2, y: layout.h * 0.87), maxWidth: layout.w * 0.8)
        }
        // Il est arrivé au bout : la feuille redevient blanche, et tout recommence.
        if picture.fade > 0 {
            context.fill(Path(CGRect(x: -30, y: -30, width: layout.w + 60, height: layout.h + 60)), with: .color(page.opacity(picture.fade)))
        }
    }

    // MARK: La feuille

    private static func drawPage(_ ctx: GraphicsContext, _ l: Layout) {
        let all = CGRect(x: -30, y: -30, width: l.w + 60, height: l.h + 60)
        ctx.fill(Path(all), with: .linearGradient(Gradient(colors: [page, page, pageShade]),
                                                  startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: l.w, y: l.h)))
        // Le pli de la feuille, sur la charnière : une ombre très douce d'un côté, un filet clair de l'autre.
        let fold = l.h * 0.09
        ctx.fill(Path(CGRect(x: l.w / 2 - fold, y: -30, width: fold, height: l.h + 60)),
                 with: .linearGradient(Gradient(colors: [shadow.opacity(0), shadow.opacity(0.04)]),
                                       startPoint: CGPoint(x: l.w / 2 - fold, y: 0), endPoint: CGPoint(x: l.w / 2, y: 0)))
        ctx.fill(Path(CGRect(x: l.w / 2, y: -30, width: 1.2, height: l.h + 60)), with: .color(Color(hex: 0xFFFFFF).opacity(0.9)))
    }

    /// Les ombres posées sur la feuille (la lumière vient d'en haut à gauche).
    private static func drawShadows(_ ctx: GraphicsContext, _ l: Layout, _ e: SisypheEngine, _ pose: Pose) {
        let r = l.x(e.radius)
        if l.x(e.rockX) - r < l.w + 40 {
            soft(ctx, center: CGPoint(x: l.x(e.rockX) + r * 0.22, y: l.ground + r * 0.03), rx: r * 1.08, ry: r * 0.2, strength: 0.07)
        }
        soft(ctx, center: CGPoint(x: l.x(e.heroX) + pose.unit * 0.06, y: l.ground + pose.unit * 0.01),
             rx: pose.unit * pose.shadow, ry: pose.unit * 0.055, strength: 0.06)
    }

    /// Une ombre aux bords doux : trois ovales l'un dans l'autre, sans flou (un flou à chaque image coûte cher).
    private static func soft(_ ctx: GraphicsContext, center: CGPoint, rx: CGFloat, ry: CGFloat, strength: Double) {
        for k in 0..<3 {
            let s = 1 - CGFloat(k) * 0.22
            let oval = CGRect(x: center.x - rx * s, y: center.y - ry * s, width: rx * 2 * s, height: ry * 2 * s)
            ctx.fill(Path(ellipseIn: oval), with: .color(shadow.opacity(strength)))
        }
    }

    // MARK: Le rocher : une boulette de papier froissé

    /// Le contour (rayon de chaque sommet, en fraction du rayon) et le ton de chaque facette.
    private static let lumps: [CGFloat] = [1.0, 0.965, 1.02, 0.97, 1.0, 0.96, 1.025, 0.975, 1.0, 0.96, 1.02, 0.97, 1.01, 0.965]
    private static let outerTones = [1, 0, 2, 1, 3, 2, 1, 0, 2, 3, 1, 2, 0, 3]
    private static let innerTones = [0, 1, 0, 2, 1, 0, 1]

    private static func drawRock(_ ctx: GraphicsContext, _ l: Layout, _ e: SisypheEngine) {
        let r = l.x(e.radius)
        let center = CGPoint(x: l.x(e.rockX), y: l.ground - r)
        guard center.x - r < l.w + 40 else { return }
        var c = ctx
        c.translateBy(x: center.x, y: center.y)
        c.rotate(by: .radians(e.rockAngle))
        let tones = [redLight, red, redDark, redDeep]

        let n = lumps.count
        func outer(_ k: Int) -> CGPoint {
            let a = CGFloat(k % n) / CGFloat(n) * 2 * .pi
            return CGPoint(x: cos(a) * r * lumps[k % n], y: sin(a) * r * lumps[k % n])
        }
        // Un deuxième tour de plis, à mi-rayon, décalé et pas tout à fait au centre.
        let m = innerTones.count
        let heart = CGPoint(x: -r * 0.1, y: -r * 0.07)
        func inner(_ k: Int) -> CGPoint {
            let a = (CGFloat(k % m) + 0.4) / CGFloat(m) * 2 * .pi
            let rr = r * (k % 2 == 0 ? 0.56 : 0.47)
            return CGPoint(x: heart.x + cos(a) * rr, y: heart.y + sin(a) * rr)
        }

        var shape = Path()
        shape.move(to: outer(0))
        for k in 1..<n { shape.addLine(to: outer(k)) }
        shape.closeSubpath()
        c.fill(shape, with: .color(red))

        // Les facettes du bord : chacune relie un côté du contour au tour de plis du milieu.
        for k in 0..<n {
            let near = inner(Int((CGFloat(k) + 0.5) / CGFloat(n) * CGFloat(m)))
            var facet = Path()
            facet.move(to: outer(k))
            facet.addLine(to: outer(k + 1))
            facet.addLine(to: near)
            facet.closeSubpath()
            c.fill(facet, with: .color(tones[outerTones[k]]))
        }
        // Les facettes du cœur.
        for k in 0..<m {
            var facet = Path()
            facet.move(to: inner(k))
            facet.addLine(to: inner(k + 1))
            facet.addLine(to: heart)
            facet.closeSubpath()
            c.fill(facet, with: .color(tones[innerTones[k]]))
        }
        // Quelques plis marqués.
        var creases = Path()
        for k in 0..<m {
            creases.move(to: heart)
            creases.addLine(to: inner(k))
            creases.addLine(to: outer(Int((CGFloat(k) + 0.4) / CGFloat(m) * CGFloat(n))))
        }
        c.stroke(creases, with: .color(redDeep.opacity(0.55)), style: StrokeStyle(lineWidth: max(1, r * 0.018), lineCap: .round, lineJoin: .round))
        c.stroke(shape, with: .color(redDeep), style: StrokeStyle(lineWidth: max(1.2, r * 0.03), lineJoin: .round))
    }

    // MARK: Le bonhomme

    private static func heroPose(_ l: Layout, _ e: SisypheEngine) -> Pose {
        let unit = l.x(e.heroHalf) * 2.2
        let x = l.x(e.heroX)
        let r = l.x(e.radius)
        let rock = CGPoint(x: l.x(e.rockX), y: l.ground - r)
        let stand: CGFloat = 0.34
        var pose = Pose(hip: CGPoint(x: x, y: l.ground - stand * unit), unit: unit)

        switch e.hero {
        case .pushing:
            // L'élan : il se ramasse (0 → 1 → 0), puis il fonce, penché en avant.
            let gather = e.windup > 0 ? sin(.pi * min(1, e.windup / SisypheEngine.windupTime)) : 0
            let dash = e.sprintLeft > 0 ? sin(.pi * min(1, e.sprintLeft / SisypheEngine.sprintTime)) : 0
            let crouch = 0.06 * CGFloat(gather)
            pose.lean = 0.3 + 0.2 * e.strain + 0.1 * dash - 0.2 * gather
            // Plus il se penche, plus ses hanches reculent : la tête ne rentre pas dans le rocher.
            pose.hip = CGPoint(x: x - CGFloat(pose.lean) * 0.2 * unit, y: l.ground - (stand - crouch) * unit)
            pose.face = (e.strain > 0.4 || e.overpowered) ? .effort : .calm
            // Les pieds : un pas par « foulée » parcourue, jambes plus en arrière quand il peine.
            let half = l.x(e.stride) / (2 * unit)
            let back = -0.04 - 0.04 * CGFloat(e.strain)
            pose.footA = step(e.walkCycle, half: half, shift: back, ground: stand - crouch)
            pose.footB = step(e.walkCycle + 1, half: half, shift: back, ground: stand - crouch)
            // Les mains à plat sur le rocher.
            pose.handA = local(CGPoint(x: rock.x + cos(.pi - 0.2) * r, y: rock.y + sin(.pi - 0.2) * r), pose)
            pose.handB = local(CGPoint(x: rock.x + cos(.pi - 0.05) * r, y: rock.y + sin(.pi - 0.05) * r), pose)

        case .tumbling:
            pose.rotation = e.heroSpin
            let hop = CGFloat(abs(sin(e.heroSpin))) * 0.06 * unit
            let center = CGPoint(x: x, y: l.ground - 0.44 * unit - hop)
            pose.hip = offset(center, CGPoint(x: 0, y: 0.13 * unit), by: pose.rotation)
            pose.footA = CGPoint(x: 0.22, y: 0.22)
            pose.footB = CGPoint(x: -0.18, y: 0.27)
            pose.handA = CGPoint(x: 0.32, y: -0.42)
            pose.handB = CGPoint(x: -0.28, y: -0.36)
            pose.face = .dizzy
            pose.shadow = 0.36

        case .dazed, .rising:
            // Couché sur le dos, la tête vers le départ, les pieds en l'air ; puis il se remet debout.
            let p = e.hero == .rising ? CGFloat(min(1, e.stateTime / SisypheEngine.riseTime)) : 0
            let ease = p * p * (3 - 2 * p)
            // La fin de la roulade : il finit de tourner jusqu'à être sur le dos.
            let settle = e.hero == .dazed ? max(0, 1 - e.stateTime / 0.15) : 0
            let flat = -Double.pi / 2 + 2 * Double.pi * ((e.heroSpin + Double.pi / 2) / (2 * Double.pi)).rounded()
            pose.rotation = e.hero == .dazed ? flat + (e.heroSpin - flat) * settle : -Double.pi / 2 * Double(1 - ease)
            let center = CGPoint(x: x, y: l.ground - (0.13 + 0.34 * ease + 0.31 * CGFloat(settle)) * unit)
            pose.hip = offset(center, CGPoint(x: 0, y: 0.13 * unit), by: pose.rotation)
            let kick = CGFloat(sin(e.time * 9)) * 0.04
            pose.footA = mix(CGPoint(x: 0.22 + kick, y: 0.22), CGPoint(x: 0.09, y: stand), ease)
            pose.footB = mix(CGPoint(x: 0.13 - kick, y: 0.3), CGPoint(x: -0.09, y: stand), ease)
            pose.handA = mix(CGPoint(x: 0.3, y: -0.35 - kick), CGPoint(x: 0.24, y: -0.14), ease)
            pose.handB = mix(CGPoint(x: 0.26 + kick, y: -0.12), CGPoint(x: 0.2, y: -0.2), ease)
            pose.face = ease > 0.6 ? .calm : .dizzy
            pose.shadow = 0.5 - 0.2 * ease

        case .cheering:
            let hop = CGFloat(abs(sin(e.stateTime * 7))) * 0.12 * unit
            pose.hip.y = l.ground - stand * unit - hop
            pose.lean = -0.08
            let wave = CGFloat(sin(e.stateTime * 11)) * 0.04
            pose.handA = CGPoint(x: 0.37 + wave, y: -0.52)
            pose.handB = CGPoint(x: -0.33 - wave, y: -0.54)
            pose.face = .happy
        }
        return pose
    }

    /// La position d'un pied pendant la marche. `cycle` avance de 1 à chaque pas : le pied reste
    /// au sol et recule pendant un pas, puis repasse devant en l'air pendant le suivant.
    private static func step(_ cycle: Double, half: CGFloat, shift: CGFloat, ground: CGFloat) -> CGPoint {
        var t = cycle.truncatingRemainder(dividingBy: 2)
        if t < 0 { t += 2 }
        if t < 1 {
            return CGPoint(x: shift + half - 2 * half * CGFloat(t), y: ground)
        }
        let u = CGFloat(t - 1)
        let ease = u * u * (3 - 2 * u)
        return CGPoint(x: shift - half + 2 * half * ease, y: ground - 0.075 * CGFloat(sin(Double(u) * .pi)))
    }

    private static func drawFigure(_ ctx: GraphicsContext, _ pose: Pose) {
        var c = ctx
        c.translateBy(x: pose.hip.x, y: pose.hip.y)
        c.rotate(by: .radians(pose.rotation))
        c.scaleBy(x: pose.unit, y: pose.unit)
        let dark = GraphicsContext.Shading.color(ink)
        let limb = StrokeStyle(lineWidth: 0.08, lineCap: .round, lineJoin: .round)
        let thin = StrokeStyle(lineWidth: 0.066, lineCap: .round, lineJoin: .round)
        let shoulder = turn(CGPoint(x: 0.035, y: -0.27), by: pose.lean)

        func leg(_ hip: CGPoint, _ target: CGPoint) {
            let foot = reach(hip, target, length: 0.22)
            var p = Path()
            p.move(to: hip)
            p.addLine(to: joint(hip, foot, length: 0.22, forward: true))
            p.addLine(to: foot)
            c.stroke(p, with: dark, style: limb)
            var toes = Path()
            toes.move(to: foot)
            toes.addLine(to: CGPoint(x: foot.x + 0.075, y: foot.y))
            c.stroke(toes, with: dark, style: thin)
        }
        func arm(_ target: CGPoint) {
            let hand = reach(shoulder, target, length: 0.19)
            var p = Path()
            p.move(to: shoulder)
            p.addLine(to: joint(shoulder, hand, length: 0.19, forward: false))
            p.addLine(to: hand)
            c.stroke(p, with: dark, style: thin)
            c.fill(Path(ellipseIn: CGRect(x: hand.x - 0.043, y: hand.y - 0.043, width: 0.086, height: 0.086)), with: dark)
        }

        // Ce qui est derrière le corps d'abord.
        leg(CGPoint(x: -0.03, y: 0), pose.footB)
        arm(pose.handB)

        // Le buste et la tête, penchés.
        var b = c
        b.rotate(by: .radians(pose.lean))
        // La tunique : un papier jaune plié en deux, la moitié du dos dans l'ombre.
        var tunic = Path()
        tunic.move(to: CGPoint(x: -0.1, y: -0.31))
        tunic.addLine(to: CGPoint(x: 0.1, y: -0.31))
        tunic.addLine(to: CGPoint(x: 0.155, y: 0.07))
        tunic.addLine(to: CGPoint(x: -0.155, y: 0.07))
        tunic.closeSubpath()
        b.fill(tunic, with: .color(gold))
        var back = Path()
        back.move(to: CGPoint(x: -0.1, y: -0.31))
        back.addLine(to: CGPoint(x: 0.02, y: -0.31))
        back.addLine(to: CGPoint(x: -0.045, y: 0.07))
        back.addLine(to: CGPoint(x: -0.155, y: 0.07))
        back.closeSubpath()
        b.fill(back, with: .color(goldDark))
        var belt = Path()
        belt.move(to: CGPoint(x: -0.128, y: -0.1))
        belt.addLine(to: CGPoint(x: 0.128, y: -0.1))
        b.stroke(belt, with: .color(red), lineWidth: 0.04)

        let head = CGPoint(x: 0.03, y: -0.5)
        let hr: CGFloat = 0.19
        b.fill(Path(ellipseIn: CGRect(x: head.x - hr, y: head.y - hr, width: hr * 2, height: hr * 2)), with: dark)
        // Le chignon, le nez, la barbe en pointe.
        b.fill(Path(ellipseIn: CGRect(x: head.x - hr - 0.03, y: head.y - 0.09, width: 0.11, height: 0.11)), with: dark)
        var nose = Path()
        nose.move(to: CGPoint(x: head.x + 0.15, y: head.y - 0.06))
        nose.addLine(to: CGPoint(x: head.x + 0.235, y: head.y + 0.015))
        nose.addLine(to: CGPoint(x: head.x + 0.15, y: head.y + 0.05))
        nose.closeSubpath()
        b.fill(nose, with: dark)
        var beard = Path()
        beard.move(to: CGPoint(x: head.x + 0.02, y: head.y + 0.12))
        beard.addLine(to: CGPoint(x: head.x + 0.2, y: head.y + 0.2))
        beard.addLine(to: CGPoint(x: head.x + 0.16, y: head.y + 0.05))
        beard.closeSubpath()
        b.fill(beard, with: dark)
        // Le bandeau rouge, sur le haut du crâne.
        var band = Path()
        var first = true
        var a = 200.0
        while a <= 331 {
            let rad = a * .pi / 180
            let p = CGPoint(x: head.x + CGFloat(cos(rad)) * hr * 0.86, y: head.y + CGFloat(sin(rad)) * hr * 0.86)
            if first {
                band.move(to: p)
                first = false
            } else {
                band.addLine(to: p)
            }
            a += 13
        }
        b.stroke(band, with: .color(red), style: StrokeStyle(lineWidth: 0.042, lineCap: .round, lineJoin: .round))

        // L'œil, selon l'humeur.
        let eye = CGPoint(x: head.x + 0.075, y: head.y - 0.015)
        let light = GraphicsContext.Shading.color(page)
        let drawn = StrokeStyle(lineWidth: 0.026, lineCap: .round, lineJoin: .round)
        switch pose.face {
        case .calm:
            b.fill(Path(ellipseIn: CGRect(x: eye.x - 0.045, y: eye.y - 0.032, width: 0.09, height: 0.064)), with: light)
            b.fill(Path(ellipseIn: CGRect(x: eye.x + 0.002, y: eye.y - 0.018, width: 0.036, height: 0.036)), with: dark)
        case .effort:
            var p = Path()
            p.move(to: CGPoint(x: eye.x - 0.035, y: eye.y - 0.035))
            p.addLine(to: CGPoint(x: eye.x + 0.035, y: eye.y))
            p.addLine(to: CGPoint(x: eye.x - 0.035, y: eye.y + 0.035))
            b.stroke(p, with: light, style: drawn)
        case .dizzy:
            var p = Path()
            p.move(to: CGPoint(x: eye.x - 0.035, y: eye.y - 0.035))
            p.addLine(to: CGPoint(x: eye.x + 0.035, y: eye.y + 0.035))
            p.move(to: CGPoint(x: eye.x + 0.035, y: eye.y - 0.035))
            p.addLine(to: CGPoint(x: eye.x - 0.035, y: eye.y + 0.035))
            b.stroke(p, with: light, style: drawn)
        case .happy:
            var p = Path()
            p.move(to: CGPoint(x: eye.x - 0.04, y: eye.y + 0.02))
            p.addLine(to: CGPoint(x: eye.x, y: eye.y - 0.03))
            p.addLine(to: CGPoint(x: eye.x + 0.04, y: eye.y + 0.02))
            b.stroke(p, with: light, style: drawn)
        }

        // Ce qui est devant le corps.
        leg(CGPoint(x: 0.03, y: 0), pose.footA)
        arm(pose.handA)
    }

    // MARK: Autour

    /// Sonné : des étoiles tournent au-dessus de sa tête.
    private static func drawStars(_ ctx: GraphicsContext, _ l: Layout, _ e: SisypheEngine, _ pose: Pose) {
        guard e.hero == .dazed else { return }
        let unit = pose.unit
        let head = offset(pose.hip, CGPoint(x: 0.03 * unit, y: -0.5 * unit), by: pose.rotation)
        for k in 0..<3 {
            let a = e.time * 5 + Double(k) * 2 * .pi / 3
            let p = CGPoint(x: head.x + CGFloat(cos(a)) * unit * 0.2, y: head.y - unit * 0.27 + CGFloat(sin(a)) * unit * 0.055)
            let s = unit * (0.055 + 0.012 * CGFloat(sin(a)))
            ctx.fill(star(at: p, size: s), with: .color(gold))
        }
    }

    private static func drawPuffs(_ ctx: GraphicsContext, _ l: Layout, _ puffs: [SisypheGame.Puff], sweat drops: Bool) {
        for p in puffs where p.sweat == drops {
            let k = CGFloat(min(1, p.age / max(0.01, p.life)))
            let r = CGFloat(p.size) * l.h * (drops ? 1 : 1 + k)
            let center = CGPoint(x: l.x(p.x), y: l.ground - CGFloat(p.y) * l.h - (drops ? 0 : r * 0.6))
            let disc = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            ctx.fill(disc, with: .color(drops ? sweat.opacity(Double(1 - k) * 0.9) : shadow.opacity(Double(1 - k) * 0.07)))
        }
    }

    /// Un texte sur une ligne, centré, rétréci s'il est plus large que la place qu'on lui donne.
    private static func fitted(_ ctx: GraphicsContext, _ text: Text, at p: CGPoint, maxWidth: CGFloat) {
        let resolved = ctx.resolve(text)
        let width = resolved.measure(in: CGSize(width: 10_000, height: 10_000)).width
        guard width > maxWidth, width > 0 else {
            ctx.draw(resolved, at: p)
            return
        }
        var c = ctx
        c.translateBy(x: p.x, y: p.y)
        c.scaleBy(x: maxWidth / width, y: maxWidth / width)
        c.draw(resolved, at: .zero)
    }

    private static func star(at p: CGPoint, size s: CGFloat) -> Path {
        var path = Path()
        for k in 0..<8 {
            let a = CGFloat(k) * .pi / 4 - .pi / 2
            let r = k % 2 == 0 ? s : s * 0.42
            let q = CGPoint(x: p.x + cos(a) * r, y: p.y + sin(a) * r)
            if k == 0 {
                path.move(to: q)
            } else {
                path.addLine(to: q)
            }
        }
        path.closeSubpath()
        return path
    }

    // MARK: Géométrie

    /// Tourne un point autour de l'origine (sens des aiguilles d'une montre, y vers le bas).
    private static func turn(_ p: CGPoint, by angle: Double) -> CGPoint {
        let c = CGFloat(cos(angle)), s = CGFloat(sin(angle))
        return CGPoint(x: p.x * c - p.y * s, y: p.x * s + p.y * c)
    }

    private static func offset(_ origin: CGPoint, _ delta: CGPoint, by angle: Double) -> CGPoint {
        let d = turn(delta, by: angle)
        return CGPoint(x: origin.x + d.x, y: origin.y + d.y)
    }

    private static func mix(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }

    /// Un point de l'écran, ramené dans le repère du bonhomme.
    private static func local(_ p: CGPoint, _ pose: Pose) -> CGPoint {
        let d = CGPoint(x: (p.x - pose.hip.x) / pose.unit, y: (p.y - pose.hip.y) / pose.unit)
        return turn(d, by: -pose.rotation)
    }

    /// Le bout d'un membre fait de deux os de longueur `length` : pas plus loin que le membre tendu.
    private static func reach(_ from: CGPoint, _ to: CGPoint, length: CGFloat) -> CGPoint {
        let dx = to.x - from.x, dy = to.y - from.y
        let d = hypot(dx, dy)
        let limit = length * 2 * 0.995
        guard d > limit else { return to }
        return CGPoint(x: from.x + dx / d * limit, y: from.y + dy / d * limit)
    }

    /// Le genou (plié vers l'avant) ou le coude (plié vers le bas) entre deux points.
    private static func joint(_ from: CGPoint, _ to: CGPoint, length: CGFloat, forward: Bool) -> CGPoint {
        let dx = to.x - from.x, dy = to.y - from.y
        let full = max(0.0001, hypot(dx, dy))
        let d = min(full, length * 2 - 0.0001)
        let ux = dx / full, uy = dy / full
        let bend = (max(0, length * length - d * d / 4)).squareRoot()
        var px = uy, py = -ux
        if forward ? px < 0 : py < 0 {
            px = -px
            py = -py
        }
        return CGPoint(x: from.x + ux * d / 2 + px * bend, y: from.y + uy * d / 2 + py * bend)
    }
}
