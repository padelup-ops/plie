import SwiftUI

// La mise en scène de l'accueil : où se pose chaque chose à l'écran, et l'image du porte-monnaie à chaque instant.
// Le mouvement lui-même est dans Scene.swift et Physics.swift.

/// Où se pose chaque chose sur l'écran.
struct Geo: Equatable {
    var size = CGSize(width: 402, height: 874)
    var purse = CGRect(x: 20, y: 123, width: 362, height: 351)
    /// Le compteur, l'objectif, l'état du jour et la mention, du haut vers le bas.
    var money = CGPoint(x: 201, y: 558)
    var goal = CGPoint(x: 201, y: 610)
    var status = CGPoint(x: 201, y: 639)
    var hint = CGPoint(x: 201, y: 667)
    var textWidth = 354.0
    /// L'anneau de la semaine, le bouton SOS et le bouton « + ».
    var ring = CGPoint(x: 62, y: 776)
    var action = CGPoint(x: 201, y: 776)
    var plus = CGPoint(x: 340, y: 776)
    var actionWidth = 186.0
    /// La ligne des libellés, sous les deux boutons ronds.
    var caption = 821.0

    init() {}

    init(size: CGSize, top: Double, bottom: Double) {
        self.size = size
        let W = Double(size.width), H = Double(size.height)
        let head = max(top, 14), foot = max(bottom, 14)
        // Les boutons remontent de 20 points pour laisser la place à leur libellé.
        let bar = H - foot - 12 - 32 - 20
        caption = bar + 32 + 13
        let texts = 176.0
        let room = bar - 32 - 18 - head - 10 - texts
        let w = min(W - 40, 400, max(220, room / 0.97))
        let h = w * 0.97
        let spare = max(0, room - h)
        let y = head + 10 + spare * 0.40
        purse = CGRect(x: (W - w) / 2, y: y, width: w, height: h)
        let t = y + h + spare * 0.25
        money = CGPoint(x: W / 2, y: t + 52)
        goal = CGPoint(x: W / 2, y: t + 104)
        status = CGPoint(x: W / 2, y: t + 133)
        hint = CGPoint(x: W / 2, y: t + 161)
        textWidth = W - 48
        let side = min(62, W * 0.16)
        ring = CGPoint(x: side, y: bar)
        plus = CGPoint(x: W - side, y: bar)
        action = CGPoint(x: W / 2, y: bar)
        actionWidth = max(120, min(W - 2 * side - 64 - 28, 220))
    }
}

/// Ce qu'il faut dessiner à un instant donné.
struct Picture {
    var frame = CGRect.zero
    var opening = 0.0
    var pills: [Float] = []
    var tokens: [Token] = []
    var lip: [CGPoint] = []
}

/// Tout ce qui est au-dessus du bord bas de la fermeture éclair : ce qui est dessous est déjà dans le porte-monnaie.
struct AboveLip: Shape {
    var lip: [CGPoint]
    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard let first = lip.first, let last = lip.last else { return p }
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: last.y))
        for q in lip.reversed() { p.addLine(to: q) }
        p.addLine(to: CGPoint(x: rect.minX, y: first.y))
        p.closeSubpath()
        return p
    }
}

@Observable
final class Stage {
    /// Faux quand plus rien ne bouge : l'écran n'est alors plus redessiné.
    private(set) var awake = true
    /// Change quand l'écran change de taille : l'animation repart alors sur le nouvel écran.
    private(set) var screen = 0
    /// Le menu « plusieurs sachets » est ouvert.
    var menu = false

    let scene = PurseScene()
    @ObservationIgnored private(set) var geo = Geo()
    /// Réduire les animations : l'argent est posé sans défilé.
    @ObservationIgnored var calm = false
    @ObservationIgnored private var last: Date?
    /// Le plus long rattrapage d'une image à l'autre. Au-delà, le temps ralentit au lieu de sauter.
    @ObservationIgnored var slowest = 0.1
    @ObservationIgnored private(set) var frames = 0
    /// Pour les captures : le temps que la scène peut encore avancer avant de se figer.
    @ObservationIgnored var budget: Double?
    @ObservationIgnored private var shown = false
    @ObservationIgnored private var tilt = 0.0

    func wake() {
        if !awake { last = nil; awake = true }
    }

    func layout(_ g: Geo) {
        guard g != geo || scene.box.w == 0 else { return }
        let first = scene.box.w == 0
        geo = g
        scene.layout(Box(x: Double(g.purse.minX), y: Double(g.purse.minY), w: Double(g.purse.width), h: Double(g.purse.height)))
        DispatchQueue.main.async {
            // Une animation en route reste liée à l'ancien écran : on en ouvre une neuve.
            if !first { self.screen += 1; self.last = nil }
            self.wake()
        }
    }

    /// Le porte-monnaie doit contenir `purse`. La première fois, tout est posé ; ensuite l'argent entre ou sort.
    func show(_ purse: Purse, full: Int, animated: Bool) {
        scene.fullCount = max(full, 2)
        scene.set(purse, animated: animated && shown && !calm)
        shown = true
        if scene.busy { wake() }
    }

    /// Le doigt pousse les pièces.
    func touch(_ p: CGPoint?) {
        scene.world.finger = p.map { Vec(Double($0.x), Double($0.y)) }
        scene.world.wake()
        wake()
    }

    /// Le téléphone penche : les pièces glissent de ce côté.
    func lean(_ x: Double) {
        guard abs(x - tilt) > 0.13 else { return }
        tilt = x
        scene.world.gravity = Vec(clamp(x, -0.7, 0.7) * 1100, 1500)
        if !scene.world.bodies.isEmpty { scene.world.wake(); wake() }
    }

    // MARK: Une image

    func frame(_ date: Date) -> Picture {
        var left = awake ? clamp(date.timeIntervalSince(last ?? date), 0, slowest) : 0
        last = date
        frames += 1
        if let b = budget { left = min(left, b); budget = b - left }
        // De petits pas : si l'écran saute des images, le mouvement garde sa vitesse.
        while left > 0.0001 {
            let step = min(left, 1.0 / 60)
            scene.step(step)
            left -= step
        }
        if !scene.events.isEmpty {
            let events = scene.events
            scene.events = []
            DispatchQueue.main.async {
                for e in events {
                    switch e {
                    case .coin: Feel.coin()
                    case .bill: Feel.bill()
                    case .out: Feel.out()
                    }
                }
            }
        }
        // Entre-temps un geste a pu tout relancer : on ne s'endort que si rien ne bouge encore.
        if !scene.busy { DispatchQueue.main.async { if !self.scene.busy { self.awake = false } } }

        var p = Picture()
        p.frame = geo.purse
        p.opening = scene.opening
        p.pills = scene.rows()
        p.tokens = scene.tokens()
        if !p.tokens.isEmpty { p.lip = scene.lip().map { CGPoint(x: $0.x, y: $0.y) } }
        return p
    }

    /// Pour les captures : où en est la scène.
    var state: String {
        "images \(frames), écran \(screen), éveillée \(awake), porte-monnaie \(Int(geo.purse.width))×\(Int(geo.purse.height)), billets \(scene.notes.count), pièces \(scene.world.bodies.count), ouverture \(String(format: "%.2f", scene.opening))"
    }
}
