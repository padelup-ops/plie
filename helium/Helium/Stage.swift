import Observation
import SwiftUI

// La scène : où est chaque chose à chaque image. Le sachet, les pilules qui volent, l'ouverture de la composition.
// `frame(_:)` avance le temps et rend tout ce qu'il y a à dessiner ; les vues ne font que le poser à l'écran.

/// Les emplacements, calculés pour la taille de l'écran : iPhone, iPhone Duo fermé ou ouvert, iPad, fenêtre de toute taille.
/// Debout, tout est en colonne. Sur un écran bas et large (Duo fermé, tourné), le sachet est à gauche et le reste à droite.
struct Geo: Equatable {
    var size = CGSize(width: 402, height: 874)
    var pouch = CGRect(x: 21, y: 70, width: 360, height: 550)
    /// L'anneau, le bouton rond et le nom ; puis leur place quand la composition est ouverte.
    var check = CGPoint(x: 62, y: 696), checkOpen = CGPoint(x: 62, y: 806)
    var side = CGPoint(x: 340, y: 696), sideOpen = CGPoint(x: 340, y: 806)
    var name = CGPoint(x: 201, y: 773), title = CGPoint(x: 201, y: 246)
    /// La largeur laissée aux textes, fermé et ouvert.
    var nameWidth = 354.0, titleWidth = 354.0
    var hero = CGPoint(x: 201, y: 146)
    var heroR = 66.0
    var sachets = CGRect(x: 29, y: 312, width: 344, height: 239)
    /// L'écart entre les sachets et la première ligne, la hauteur d'une ligne, et jusqu'où elles peuvent descendre.
    var rowsGap = 18.0
    var rowH = 44.0
    var rowsEnd = 737.0
    var captionY = 755.0
    var actionY = 806.0

    init() {}

    /// `camera` : l'appareil photo qui mord sur l'écran d'un iPhone Duo fermé ; le sachet reste centré et l'évite.
    init(size: CGSize, top: Double, bottom: Double, leading: Double = 0, trailing: Double = 0, camera: CGRect? = nil) {
        self.size = size
        let W = Double(size.width), H = Double(size.height)
        let head = max(top, 14), foot = max(bottom, 14)
        if H < 520 && W > H * 1.2 { aside(W, H, head, foot, leading, trailing) } else { column(W, H, head, foot, camera) }
    }

    private mutating func column(_ W: Double, _ H: Double, _ head: Double, _ foot: Double, _ camera: CGRect?) {
        let mid = W / 2
        // Le sachet : plus grand sur un iPad, moins large si l'écran est court.
        let room = H - head - 8 - 128 - foot                        // le corps et sa poche (0,257 de la largeur)
        var w = min(W - 42, W >= 500 ? clamp(H * 0.46, 380, 480) : 380, max(260, room / 1.477))
        if let c = camera, Double(c.minX) > mid, Double(c.maxY) > head + 8 { w = min(w, 2 * (Double(c.minX) - 9 - mid)) }
        let hang = w * 0.257
        let h = min(max(220, room - hang), w * 1.72)
        let y = head + 8 + max(0, room - hang - h) * 0.42
        let left = mid - w / 2, end = y + h + hang
        pouch = CGRect(x: left, y: y, width: w, height: h)
        check = CGPoint(x: left + 41, y: end - 16)
        side = CGPoint(x: left + w - 41, y: end - 16)
        name = CGPoint(x: mid, y: end + 61)
        nameWidth = min(W - 48, 480)
        titleWidth = nameWidth
        // La composition : on serre un peu sur les petits écrans, on l'agrandit et on la centre sur les grands.
        let k = clamp((H - head - foot) / 778, 0.74, max(1, w / 380))
        rowH = 44 * clamp(k, 0.82, 1.1)
        let spare = max(0, H - head - foot - (507 * k + 4 * rowH + 137) - 60)
        let top = head + spare * 0.42
        heroR = 66 * k
        hero = CGPoint(x: mid, y: top + 18 * k + heroR)
        title = CGPoint(x: mid, y: top + 184 * k)
        actionY = H - foot - 34 - spare * 0.58
        captionY = actionY - 51
        rowsEnd = captionY - 18
        rowsGap = 18 * k
        checkOpen = CGPoint(x: check.x, y: actionY)
        sideOpen = CGPoint(x: side.x, y: actionY)
        let sw = min(W - 58, 360 * max(1, k))
        sachets = CGRect(x: mid - sw / 2, y: top + 250 * k, width: sw, height: 239 * k)
    }

    private mutating func aside(_ W: Double, _ H: Double, _ head: Double, _ foot: Double, _ leading: Double, _ trailing: Double) {
        let start = max(leading, 12), end = W - max(trailing, 12)
        let room = H - head - 8 - foot - 4
        let w = min((end - start) * 0.46, room / 1.477, 380)
        pouch = CGRect(x: start + 12, y: head + 4, width: w, height: room - w * 0.257)
        let right = start + 12 + w, mid = (right + end) / 2
        name = CGPoint(x: mid, y: H * 0.35)
        nameWidth = min(end - right - 32, 420)
        let half = min(62, (end - right) / 2 - 40)
        check = CGPoint(x: mid - half, y: H * 0.35 + 134)
        side = CGPoint(x: mid + half, y: H * 0.35 + 134)
        // La composition : la pilule et son nom à gauche, les sachets et leurs lignes à droite.
        let page = (end - start) / 2, x = start + page / 2
        let k = clamp((H - head - foot) / 430, 0.7, 1.1)
        heroR = 58 * k
        hero = CGPoint(x: x, y: head + 16 * k + heroR)
        title = CGPoint(x: x, y: head + 172 * k)
        titleWidth = page - 28
        actionY = H - foot - 36
        captionY = actionY - 54
        checkOpen = CGPoint(x: x - min(104, page / 2 - 34), y: actionY)
        sideOpen = CGPoint(x: x + min(104, page / 2 - 34), y: actionY)
        rowH = 40
        rowsGap = 10
        rowsEnd = H - foot - 2
        sachets = CGRect(x: start + page + 8, y: head + 12, width: page - 20, height: 239 * k)
    }

    /// Le sachet s'arrête plus haut quand il y a quatre composants.
    func sachets(rows: Int) -> CGRect {
        var r = sachets
        r.size.height = clamp(rowsEnd - Double(rows) * rowH - rowsGap - Double(r.minY), 110, Double(r.height))
        return r
    }
}

struct Sprite: Identifiable {
    var id: String
    var shape: PillShape
    var c1: PillTint
    var c2: PillTint
    var pos: CGPoint
    var radius: Double
    var axes: Axes
    var open = 0.0
    var alpha = 1.0
}

/// Le disque « +1 » de l'anneau. `tint2` : la seconde moitié, pour une gélule de deux couleurs.
struct Badge {
    var tint: PillTint
    var tint2: PillTint?
    var scale: Double
    var alpha: Double
    var text: Double
    var check: Double
}

/// Un éclat : une miette de pilule, ou un bout du film qui a cédé.
struct Bit: Equatable {
    var x: Double
    var y: Double
    var size: Double
    var angle: Double
    var alpha: Double
    var tint: PillTint
    var film = false
    var seed: Int

    /// Un nombre entre 0 et 1, toujours le même pour le même éclat.
    static func chance(_ seed: Int, _ k: Int) -> Double {
        let v = sin(Double(seed) * 12.9898 + Double(k) * 78.233) * 43758.5453
        return v - v.rounded(.down)
    }
}

/// Ce qui passe devant tout le reste : les pilules en vol et les bouts de film.
struct Front {
    var sprites: [Sprite] = []
    var bits: [Bit] = []
}

/// L'arrivée sur l'anneau : la pilule se brise, le « +1 » en sort. Compté depuis le centre de l'anneau.
struct Landing {
    var sprite: Sprite?
    var bits: [Bit] = []
    var coin: Badge?
}

/// Tout ce qu'il y a à dessiner pour une image.
struct Picture {
    var frame = CGRect.zero
    var pocket = 1.0
    var columns = 1.0
    var gap = 0.0
    var corner = 28.0
    var seal = 1.0
    var tear = CGPoint.zero
    var tearAmount = 0.0
    var tearRadius = 60.0
    /// De combien la poche est étirée, et la secousse du film quand il cède (1 à 0).
    var pull = CGPoint.zero
    var shock = 0.0
    var pills: [Float] = []
    var slide = 0.0
    var open = 0.0
    var sprites: [Sprite] = []
    /// Les billes visibles et ce qu'elles représentent déjà. Tout ce qui bouge doit passer par ici : SwiftUI ne redessine
    /// un Canvas ou une liste que si les valeurs qu'on lui donne ont changé.
    var beads: [Spot] = []
    var beadRadius = 5.7
    var percents: [Double] = []

    struct Spot: Equatable { var column: Int; var x: Double; var y: Double }
}

@Observable
final class Stage {
    /// Faux quand plus rien ne bouge : l'écran n'est alors plus redessiné.
    private(set) var awake = true
    /// Change quand l'écran change (pli, rotation, fenêtre) : l'animation repart alors sur le nouvel écran.
    private(set) var screen = 0
    private(set) var detail: Dose?
    /// Vrai une fois la composition en place (le bouton « Prendre » apparaît).
    private(set) var settled = false
    private(set) var closing = false
    var day = Day.today
    var menu = false
    /// Les pilules en route vers l'anneau : leur part ne se colore qu'à l'arrivée.
    private(set) var flying: Set<String> = []

    @ObservationIgnored let world = PillWorld()
    @ObservationIgnored let beads = BeadWorld()
    @ObservationIgnored private(set) var geo = Geo()
    @ObservationIgnored var calm = false                       // réduire les animations
    @ObservationIgnored var onTake: (String) -> Void = { _ in }
    @ObservationIgnored var composition = Composition([], .eu)

    @ObservationIgnored private var last: Date?
    /// Le plus long rattrapage d'une image à l'autre. Au-delà, le temps ralentit au lieu de sauter.
    @ObservationIgnored var slowest = 0.1
    /// Pour les captures : le temps qui reste avant que la scène se fige.
    @ObservationIgnored var budget: Double?
    @ObservationIgnored private(set) var frames = 0
    /// Pour les captures : les billes réellement dessinées à l'écran la dernière fois.
    @ObservationIgnored var drawn = 0
    @ObservationIgnored private var open = Spring(0, stiffness: 95, damping: 17)
    @ObservationIgnored private var crack = Spring(0, stiffness: 160, damping: 20)
    @ObservationIgnored private var slide = Spring(0, stiffness: 150, damping: 21)
    @ObservationIgnored private var pendingDay: Int?
    @ObservationIgnored private var hold: Hold?
    @ObservationIgnored private var tear = Tear()
    @ObservationIgnored private var flights: [Flight] = []
    @ObservationIgnored private var incoming: Set<String> = []
    @ObservationIgnored private var burst: Burst?
    @ObservationIgnored private var scraps: Scraps?
    /// La poche qu'on étire : son écart au repos, la tension du film (0 à 1) et sa secousse quand il cède.
    @ObservationIgnored private var pullX = Spring(0, stiffness: 900, damping: 56)
    @ObservationIgnored private var pullY = Spring(0, stiffness: 900, damping: 56)
    @ObservationIgnored private var strain = 0.0
    @ObservationIgnored private var shock = 0.0
    @ObservationIgnored private var hero: Body?
    @ObservationIgnored private var takeAfter = false
    @ObservationIgnored private var poured = false
    @ObservationIgnored private var doses: [Dose] = []
    @ObservationIgnored private var touch: Touch?
    @ObservationIgnored private var tilt = 0.0

    /// Le doigt sur la pilule de la poche : il appuie, ou il la tire de `reach`.
    private struct Hold { var id: String; var age = 0.0; var fired = false; var reach: Vec?; var strain = 0.0 }
    /// Le trou laissé dans le film ; il se referme tout seul. Sa place se compte depuis la poche au repos.
    private struct Tear {
        var at = Vec.zero
        var radius = 60.0
        var age = 9.0
        var value: Double { 1 - smooth(0.13, 0.42, age) }
    }
    /// Une pilule en l'air : lancée vers le haut, elle retombe sur l'anneau. `back` : le même chemin à l'envers.
    private struct Flight {
        var id: String
        var shape: PillShape
        var c1: PillTint
        var c2: PillTint
        var from: Vec
        var to: Vec
        var r0: Double
        var r1: Double
        var a0: Double
        var a1: Double
        var swell = 1.4
        var top = 0.0
        var up = 0.0
        var time = 1.0
        var age = 0.0
        var back = false
    }
    private struct Burst { var id: String; var shape: PillShape; var c1: PillTint; var c2: PillTint; var r: Double; var age = 0.0 }
    private struct Scraps { var at: Vec; var radius: Double; var age = 0.0 }
    private struct Touch { var start: CGPoint; var began: Date; var body: String?; var pushing = false; var sliding = false; var moved = false }

    // MARK: Mise en place

    func wake() {
        if !awake { last = nil; awake = true }
    }

    func layout(_ g: Geo) {
        guard g != geo || world.right == 0 else { return }
        let first = world.right == 0
        let old = geo.pouch
        geo = g
        let p = g.pouch
        world.left = p.minX + 6.5; world.right = p.maxX - 6.5; world.top = p.minY + 7; world.bottom = p.maxY - 6.5
        world.pocket = Vec(p.midX, p.maxY + p.width * 0.034)
        if !first {
            for i in world.bodies.indices {
                world.bodies[i].pos = Vec(p.minX + (world.bodies[i].pos.x - old.minX) / old.width * p.width,
                                          p.minY + (world.bodies[i].pos.y - old.minY) / old.height * p.height)
            }
        }
        // On a plié, déplié ou tourné pendant que la composition est ouverte : les billes retombent dans les nouveaux sachets.
        if !first && detail != nil && !closing && poured { pour() }
        world.wake()
        DispatchQueue.main.async {
            // Une animation en route au moment du pli reste liée à l'écran qui s'éteint : on en ouvre une neuve.
            if !first { self.screen += 1; self.last = nil }
            self.wake()
        }
    }

    /// Met le contenu du sachet en accord avec ce qui reste à prendre. `drop` : le sachet vient d'arriver.
    func sync(_ all: [Dose], drop: Bool = false) {
        doses = all
        let left = Array(all.filter { $0.status == .pending }.prefix(12))
        let ids = Set(left.map(\.id))
        if drop { world.bodies = []; incoming = [] }
        world.bodies.removeAll { !ids.contains($0.id) }
        incoming.formIntersection(ids)
        let size = Double(geo.pouch.width) / 360
        let crowd = left.count <= 7 ? 1.0 : left.count <= 9 ? 0.90 : 0.80
        world.unit = size * crowd * clamp(Double(geo.pouch.height) / 430, 0.82, 1)
        var made = 0
        for d in left where !incoming.contains(d.id) {
            if let i = world.bodies.firstIndex(where: { $0.id == d.id }) {
                world.bodies[i].shape = d.treatment.shape
                world.bodies[i].c1 = d.treatment.tint
                world.bodies[i].c2 = d.treatment.tint2
            } else {
                let p = geo.pouch
                let k = Double(made)
                let spread = [0.50, 0.24, 0.76, 0.36, 0.66, 0.16, 0.84]
                let x = p.minX + p.width * spread[made % spread.count]
                let y = p.minY + p.height * (0.55 - 0.13 * floor(k / 3)) - Double(made % 3) * 24
                var b = Body(id: d.id, shape: d.treatment.shape, c1: d.treatment.tint, c2: d.treatment.tint2,
                             pos: Vec(x, max(y, world.top + 60)), angle: 0.5 + k * 1.3)
                b.scale.jump(world.unit)
                world.bodies.append(b)
                made += 1
            }
        }
        seat()
        world.wake()
        wake()
    }

    /// La prochaine pilule prend place dans la poche, une fois le trou de la précédente refermé.
    private func seat() {
        let first = next?.id
        for i in world.bodies.indices {
            world.bodies[i].pocket = world.bodies[i].id == first && (world.bodies[i].pocket || tear.age > Self.mended)
        }
    }
    private static let mended = 0.36

    /// Tout est posé tout de suite : premier affichage et captures.
    func settleNow() {
        world.settle()
        world.wake()
        wake()
    }

    // MARK: Prendre

    var next: Dose? { doses.first { $0.status == .pending } }

    /// La taille du sachet par rapport à celui de l'iPhone.
    private var size: Double { Double(geo.pouch.width) / 360 }
    private var pull: Vec { Vec(pullX.value, pullY.value) }
    /// La pesanteur des pilules en l'air, en points par seconde carrée.
    private static let fall = 1670.0

    /// Le chemin d'une pilule entre `from` et l'anneau : une vraie chute, le sommet dans le haut du sachet.
    private func flight(_ d: Dose, from: Vec, radius: Double, angle: Double, swell: Double) -> Flight {
        let t = d.treatment, to = Vec(geo.check.x, geo.check.y)
        // Elle arrive à plat, un peu plus petite que l'anneau.
        let turn = t.shape == .drop ? 2 * Double.pi : Double.pi
        var f = Flight(id: d.id, shape: t.shape, c1: t.tint, c2: t.tint2, from: from, to: to, r0: radius,
                       r1: 29 / (1 + 0.86 * t.shape.half / t.shape.radius) * (t.shape == .drop ? 0.8 : 1),
                       a0: angle, a1: ((angle - turn) / turn).rounded() * turn, swell: swell)
        let g = Self.fall * size
        f.top = min(Double(geo.pouch.minY + geo.pouch.height * 0.38), from.y - 34 * size, to.y - 60)
        f.up = (2 * (from.y - f.top) / g).squareRoot()
        f.time = calm ? 0.35 : f.up + (2 * (to.y - f.top) / g).squareRoot()
        return f
    }

    /// La pilule crève le film, s'envole et retombe sur l'anneau.
    func pop(_ id: String) {
        guard let d = doses.first(where: { $0.id == id }), let b = world.bodies.first(where: { $0.id == id }) else { onTake(id); return }
        flights.append(flight(d, from: b.pos, radius: b.R * (1 + Self.bulge * strain), angle: b.angle, swell: 1.36))
        tear = Tear(at: b.pos - pull, radius: b.R * 1.12 + b.L * 0.40, age: 0)
        if !calm {
            scraps = Scraps(at: b.pos, radius: b.R)
            shock = 1
            // La rupture secoue les autres.
            for i in world.bodies.indices where world.bodies[i].id != id {
                let away = world.bodies[i].pos - b.pos, l = max(away.length, 1)
                world.bodies[i].vel += away * (150 * smooth(260, 60, l) / l)
            }
        }
        letGo()
        strain = 0
        world.bodies.removeAll { $0.id == id }
        world.wake()
        flying.insert(id)
        Feel.pop()
        onTake(id)
        wake()
    }
    private static let bulge = 0.11

    /// Le doigt lâche : la poche revient en tremblant.
    private func letGo() {
        hold = nil
        pullX.target = 0; pullX.stiffness = 340; pullX.damping = 15
        pullY.target = 0; pullY.stiffness = 340; pullY.damping = 15
    }

    /// Le film résiste : plus on tire, moins il suit.
    private func stretch(_ d: Vec) -> Vec {
        let v = Vec(d.x * 0.6, d.y < 0 ? d.y * 0.2 : d.y), l = v.length, most = 112 * size
        return l < 0.01 ? .zero : v * (most * (1 - exp(-l / most)) / l)
    }

    /// Une prise annulée : la pilule fait le chemin inverse. À appeler avant de remettre la prise dans la liste.
    func bringBack(_ d: Dose) {
        guard d.day == day, detail == nil else { return }
        incoming.insert(d.id)
        let shape = d.treatment.shape
        var f = flight(d, from: world.pocket, radius: shape.radius * shape.pocketScale * size, angle: shape.pocketAngle * .pi / 180, swell: 1.36)
        f.back = true
        // Rappelée en plein vol, elle fait demi-tour où elle est.
        if let now = flights.first(where: { $0.id == d.id && !$0.back }) { f.age = max(0, f.time - now.age) }
        flights.removeAll { $0.id == d.id }
        if let old = burst?.id { flying.remove(old) }
        flying.remove(d.id)
        burst = nil
        flights.append(f)
        wake()
    }

    // MARK: Changer de jour

    func go(to new: Int) {
        guard new != day, pendingDay == nil, detail == nil else { return }
        menu = false
        pendingDay = new
        slide.target = -Double(geo.pouch.maxY) - 140
        slide.stiffness = 210
        slide.damping = 29
        wake()
    }
    @ObservationIgnored var onDay: (Int) -> Void = { _ in }

    // MARK: Composition

    func openDetail(_ id: String, _ c: Composition) {
        guard detail == nil, let d = doses.first(where: { $0.id == id }), let b = world.bodies.first(where: { $0.id == id }) else { return }
        letGo()
        menu = false
        composition = c
        hero = b
        poured = false
        takeAfter = false
        open.target = 1
        withAnimation(.easeOut(duration: 0.35).delay(calm ? 0 : 0.18)) { detail = d }
        withAnimation(.spring(duration: 0.45, bounce: 0.18).delay(calm ? 0 : 0.42)) { settled = true }
        Feel.press(0.7)
        wake()
    }

    func closeDetail(taking: Bool) {
        guard detail != nil, !closing else { return }
        takeAfter = taking
        withAnimation(.easeIn(duration: 0.18)) { settled = false }
        withAnimation(.easeIn(duration: 0.2)) { closing = true }
        if beads.beads.isEmpty || !poured { leave() } else { crack.target = 1; beads.close() }
        Feel.press(0.5)
        wake()
    }

    /// Les billes sont rentrées : le sachet se reforme.
    private func leave() {
        crack.target = 0
        open.target = 0
        poured = true
        beads.beads = []
        guard let d = detail else { return }
        let taking = takeAfter
        DispatchQueue.main.async {
            if taking {
                self.flying.insert(d.id)
                self.flights.append(self.flight(d, from: Vec(self.geo.hero.x, self.geo.hero.y), radius: self.geo.heroR * self.heroScale(d.treatment.shape),
                                                angle: self.heroAngle(d.treatment.shape), swell: 1.08))
                self.world.bodies.removeAll { $0.id == d.id }
                self.hero = nil
                Feel.pop()
                self.onTake(d.id)
            }
            withAnimation(.easeOut(duration: 0.25)) { self.detail = nil; self.closing = false }
            self.world.wake()
            self.wake()
        }
    }

    private func heroAngle(_ s: PillShape) -> Double { s == .drop ? 0.12 : s.half > 0 ? -0.36 : 0.42 }
    private func heroScale(_ s: PillShape) -> Double { s.half > 0 ? 0.62 : s == .drop ? 0.62 : 1 }

    var sachets: CGRect { geo.sachets(rows: max(composition.parts.count, 1)) }
    var gap: Double { 16 }

    // MARK: Le doigt

    func touchChanged(_ p: CGPoint, start: CGPoint) {
        let v = Vec(p.x, p.y)
        if touch == nil {
            let hit = detail == nil ? world.bodies.filter { $0.distance(Vec(start.x, start.y)) < 10 }.min { $0.distance(Vec(start.x, start.y)) < $1.distance(Vec(start.x, start.y)) } : nil
            touch = Touch(start: start, began: Date(), body: hit?.id)
            if let hit, hit.pocket, day == Day.today {
                hold = Hold(id: hit.id)
                Feel.press(0.5)
            }
            wake()
        }
        guard var t = touch else { return }
        let dx = p.x - t.start.x, dy = p.y - t.start.y
        // La pilule de la poche se tire vers soi ; poussée vers le haut, elle échappe au doigt.
        if hold?.fired == false, hold?.reach != nil || dx * dx + dy * dy > 25 {
            if dy < -24 && abs(dy) > abs(dx) { letGo(); t.pushing = true; t.moved = true } else {
                hold?.reach = Vec(dx, dy)
                let to = stretch(Vec(dx, dy))
                pullX.target = to.x; pullX.stiffness = 900; pullX.damping = 56
                pullY.target = to.y; pullY.stiffness = 900; pullY.damping = 56
            }
        }
        if !t.moved && dx * dx + dy * dy > 100 {
            t.moved = true
            if hold != nil {
                // Le doigt tient la pilule : il ne bouscule pas les autres.
            } else if detail != nil {
                t.pushing = true
            } else {
                // Parti d'un endroit vide, un geste vertical change de sachet ; sinon le doigt bouscule les pilules.
                let high = world.bodies.map { $0.pos.y - $0.R - $0.L * abs($0.axis.y) }.min() ?? .infinity
                if t.body == nil && t.start.y < high - 14 && abs(dy) > abs(dx) { t.sliding = true } else { t.pushing = true }
            }
        }
        if t.pushing {
            if detail != nil { beads.finger = v; beads.wake() } else { world.finger = v; world.wake() }
        }
        if t.sliding && pendingDay == nil {
            slide.value = dy < 0 ? dy * 0.85 : dy * 0.35
            slide.target = slide.value
            slide.speed = 0
        }
        touch = t
        wake()
    }

    /// Rend l'identifiant de la pilule touchée d'un geste court.
    func touchEnded(_ velocity: CGFloat) -> String? {
        defer { touch = nil; world.finger = nil; beads.finger = nil; world.wake(); wake() }
        guard let t = touch else { return nil }
        let fired = hold?.fired == true
        if !fired, let h = hold {
            // Un coup sec vers soi suffit.
            if let d = h.reach, d.y > 26 * size, velocity > 700 {
                hold?.fired = true
                DispatchQueue.main.async { self.pop(h.id) }
                return nil
            }
            letGo()
        }
        if t.sliding {
            let far = slide.value < -70 || velocity < -500
            let down = slide.value > 26 || velocity > 700
            if far && Day.between(Day.today, day) < 7 { go(to: Day.add(day, 1)) } else if down && day > Day.today { go(to: Day.add(day, -1)) }
            if pendingDay == nil { slide.target = 0 }
            return nil
        }
        if !t.moved && !fired && Date().timeIntervalSince(t.began) < 0.34 { return t.body }
        return nil
    }

    func lean(_ x: Double) {
        guard abs(x - tilt) > 0.13 else { return }
        tilt = x
        world.gravity = Vec(clamp(x, -0.7, 0.7) * 1100, 1500)
        if !world.bodies.isEmpty { world.wake(); wake() }
    }

    // MARK: Une image

    func frame(_ date: Date) -> Picture {
        var left = awake ? clamp(date.timeIntervalSince(last ?? date), 0, slowest) : 0
        last = date
        if let b = budget { left = min(left, b); budget = b - left }
        frames += 1
        // De petits pas : si l'écran saute des images, le mouvement garde sa vitesse.
        while left > 0.0001 {
            let step = min(left, 1.0 / 60)
            advance(step)
            left -= step
        }
        return picture()
    }

    private func advance(_ dt: Double) {
        guard dt > 0 else { return }
        open.step(dt)
        crack.step(dt)
        slide.step(dt)
        if open.target == 0 { world.step(dt) }

        // Le sachet est sorti par le haut : le suivant arrive.
        if let new = pendingDay, slide.value < -Double(geo.pouch.maxY) - 100 {
            pendingDay = nil
            slide.stiffness = 130
            slide.damping = 17
            slide.value = -Double(geo.pouch.maxY) - 120
            slide.speed = 0
            slide.target = 0
            DispatchQueue.main.async { self.day = new; self.onDay(new) }
        }

        // Le film se tend sous le doigt, craque, puis cède.
        if var h = hold, !h.fired {
            h.age += dt
            let before = h.strain
            // Maintenue sans bouger, elle cède avec le temps ; tirée, selon la distance. À moitié tirée et retenue, elle finit par céder aussi.
            let far = h.reach.map { Vec($0.x * 0.6, max($0.y, 0)).length / (66 * size) } ?? 0
            let still = smooth(0.10, calm ? 0.45 : 0.80, h.age) * (1 - smooth(0.14, 0.30, far))
            h.strain = clamp(max(still, far + 0.6 * smooth(0.9, 2.1, h.age) * smooth(0.2, 0.5, far)), 0, 1)
            for k in [0.14, 0.30, 0.45, 0.59, 0.72, 0.84, 0.94] where before < k && h.strain >= k { Feel.strain(k) }
            if h.strain >= 1 {
                h.fired = true
                let id = h.id
                DispatchQueue.main.async { self.pop(id) }
            }
            hold = h
        }
        let tense = hold?.strain ?? 0
        strain += (tense - strain) * min(1, dt * (tense > strain ? 34 : 12))
        if tense == 0 && strain < 0.004 { strain = 0 }
        pullX.step(dt)
        pullY.step(dt)
        if world.pull != pull { world.pull = pull; world.wake() }
        shock = max(0, shock - dt / 0.26)
        if tear.age < 1 {
            let before = tear.age
            tear.age += dt
            if before <= Self.mended && tear.age > Self.mended { seat(); world.wake() }
        }
        if let c = scraps { scraps = c.age + dt > 0.7 ? nil : Scraps(at: c.at, radius: c.radius, age: c.age + dt) }

        for i in flights.indices { flights[i].age += dt }
        for f in flights where f.age >= f.time {
            let id = f.id
            if f.back {
                incoming.remove(id)
                if doses.contains(where: { $0.id == id }) {
                    var b = Body(id: id, shape: f.shape, c1: f.c1, c2: f.c2, pos: f.from, angle: f.a0)
                    b.scale.jump(f.r0 / f.shape.radius)
                    b.pocket = next?.id == id
                    world.bodies.append(b)
                    world.wake()
                    // Le film se referme sur elle.
                    tear = Tear(at: f.from, radius: f.r0 * 1.08, age: 0.10)
                    if !calm { strain = 0.9; shock = 0.6 }
                }
                DispatchQueue.main.async { self.flying.remove(id); Feel.land() }
            } else {
                if let old = burst?.id { DispatchQueue.main.async { self.flying.remove(old) } }
                burst = Burst(id: id, shape: f.shape, c1: f.c1, c2: f.c2, r: f.r1, age: calm ? 0.30 : 0)
                if !calm { DispatchQueue.main.async { Feel.shatter() } }
            }
        }
        flights.removeAll { $0.age >= $0.time }
        if var b = burst {
            let before = b.age
            b.age += dt
            if before < 0.34 && b.age >= 0.34 { DispatchQueue.main.async { Feel.land() } }
            // Le « +1 » couvre l'anneau : sa part se colore dessous.
            let id = b.id
            if before < 0.52 && b.age >= 0.52 { DispatchQueue.main.async { self.flying.remove(id) } }
            burst = b.age > 1.5 ? nil : b
        }

        // La composition.
        if detail != nil && !closing && !poured && open.value > 0.93 {
            poured = true
            pour()
        }
        if poured && !beads.beads.isEmpty {
            beads.step(dt)
            if closing {
                if beads.emptied { leave() }
            } else {
                let out = beads.beads.contains { $0.state < 2 }
                crack.target = out ? 1 : 0
            }
        }

        // Entre-temps un geste a pu tout relancer : on ne s'endort que si rien ne bouge encore.
        if !busy { DispatchQueue.main.async { if !self.busy { self.awake = false } } }
    }

    /// Quelque chose bouge encore. Composition ouverte, les pilules du sachet sont rangées et ne comptent pas.
    private var busy: Bool {
        if (open.target == 0 && !world.asleep) || !open.settled || !crack.settled || !slide.settled { return true }
        if hold != nil || touch != nil || tear.age < 1 || !flights.isEmpty || burst != nil || scraps != nil || closing || pendingDay != nil { return true }
        if strain > 0 || shock > 0 || !pullX.settled || !pullY.settled { return true }
        return detail != nil && (!beads.asleep || !poured)
    }

    /// Pour les captures : où en est la scène.
    var state: String {
        "images \(frames), écran \(screen), éveillée \(awake), sachet \(Int(geo.pouch.width))×\(Int(geo.pouch.height)), ouverture \(String(format: "%.2f", open.value)), fissure \(String(format: "%.2f", crack.value)), billes \(beads.columns.map(\.landed))/\(beads.columns.map(\.total)), dessinées \(drawn)"
    }

    private func pour() {
        let parts = composition.parts
        guard !parts.isEmpty else { beads.beads = []; return }
        let r = sachets, n = Double(parts.count)
        let w = (r.width - gap * (n - 1)) / n
        let rects = parts.indices.map { i -> (Double, Double) in
            let x = r.minX + Double(i) * (w + gap)
            return (x + 7, x + w - 7)
        }
        beads.fill(rects: rects, top: r.minY + 8, bottom: r.maxY - 7, line: lineY, percents: parts.map { $0.percent ?? 60 },
                   source: Vec(geo.hero.x, geo.hero.y + 6))
        crack.target = 1
        Feel.pour()
    }

    var lineY: Double { sachets.minY + sachets.height * 0.30 }

    /// L'anneau après une prise : la pilule se casse en deux dans un nuage de miettes, tout se rassemble, le « +1 » en sort.
    var landing: Landing? {
        guard let b = burst else { return nil }
        let a = b.age
        var l = Landing()
        let gather = smooth(0.24, 0.38, a)
        if a < 0.46 && !calm {
            let split = 1 - pow(1 - clamp(a / 0.10, 0, 1), 3)
            if a < 0.40 {
                l.sprite = Sprite(id: "brisée", shape: b.shape, c1: b.c1, c2: b.c2, pos: .zero, radius: b.r, axes: Axes(0, 0, 0),
                                  open: 1.7 * split * (1 - gather), alpha: 1 - smooth(0.31, 0.39, a))
            }
            let n = 12
            for i in 0..<n {
                let way = 2 * .pi * (Double(i) + 0.8 * Bit.chance(i, 1)) / Double(n), far = 30 + 27 * Bit.chance(i, 2)
                let out = far * (0.45 + 0.55 * (1 - pow(1 - clamp(a / 0.24, 0, 1), 2.4))) * (1 - 0.72 * gather)
                l.bits.append(Bit(x: cos(way) * out * 1.06, y: sin(way) * out + 26 * a * a, size: 1.7 + 5.2 * pow(Bit.chance(i, 3), 2.2),
                                  angle: way + a * 7 * (Bit.chance(i, 4) - 0.5), alpha: 1 - smooth(0.36, 0.45, a),
                                  tint: b.shape == .capsule && cos(way) > 0 ? b.c2 : b.c1, seed: i))
            }
        }
        if a > 0.27 {
            let up = smooth(0.28, 0.46, a), down = smooth(1.0, 1.18, a)
            l.coin = Badge(tint: b.c1, tint2: b.shape == .capsule ? b.c2 : nil,
                           scale: mix(0.56, 1, up) * (1 + 0.07 * sin(.pi * clamp((a - 0.38) / 0.26, 0, 1))) * mix(1, 0.60, down),
                           alpha: smooth(0.27, 0.33, a) * (1 - smooth(1.28, 1.5, a)), text: smooth(0.30, 0.38, a) * (1 - smooth(1.02, 1.12, a)),
                           check: smooth(1.08, 1.18, a))
        }
        return l
    }

    /// Les pilules en l'air, et les bouts de film arrachés.
    var front: Front {
        var s = Front()
        for f in flights { s.sprites.append(sprite(f)) }
        if let c = scraps {
            let t = c.age
            for i in 0..<9 {
                let way = -.pi * (0.08 + 0.84 * (Double(i) + Bit.chance(i, 5)) / 9)
                let speed = (150 + 300 * Bit.chance(i, 6)) * size
                s.bits.append(Bit(x: c.at.x + cos(way) * (c.radius * 0.95 + speed * t), y: c.at.y + sin(way) * (c.radius * 0.95 + speed * t) + 560 * size * t * t,
                                  size: (2.6 + 5 * Bit.chance(i, 7)) * size, angle: way + t * 14 * (Bit.chance(i, 8) - 0.5), alpha: 1 - smooth(0.30, 0.68, t),
                                  tint: .white, film: true, seed: 40 + i))
            }
        }
        return s
    }

    private func sprite(_ f: Flight) -> Sprite {
        let t = f.back ? f.time - f.age : f.age, e = clamp(t / f.time, 0, 1)
        var pos = CGPoint(x: mix(f.from.x, f.to.x, e), y: mix(f.from.y, f.to.y, e)), r = mix(f.r0, f.r1, e), axes = Axes(0, 0, f.a0)
        if !calm {
            // Elle monte, ralentit, retombe ; elle grossit en venant vers nous et fait un tour sur elle-même.
            let late = clamp(t, 0, f.time) - f.up
            pos.y = f.top + Self.fall * size / 2 * late * late
            let big = f.r0 * f.swell
            r = late < 0 ? mix(f.r0, big, sin(.pi / 2 * (1 + late / max(f.up, 0.01)))) : mix(big, f.r1, smooth(0, f.time - f.up, late))
            axes = Axes(2 * .pi * e, 0.42 * sin(2 * .pi * e), mix(f.a0, f.a1, e))
        }
        return Sprite(id: "vol-" + f.id, shape: f.shape, c1: f.c1, c2: f.c2, pos: pos, radius: r, axes: axes)
    }

    private func picture() -> Picture {
        var s = Picture()
        let o = clamp(open.value, 0, 1.04)
        s.open = o
        s.slide = slide.value
        let p = geo.pouch, q = sachets
        func m(_ a: CGFloat, _ b: CGFloat) -> Double { mix(a, b, o) }
        s.frame = CGRect(x: m(p.minX, q.minX), y: m(p.minY, q.minY) + slide.value, width: m(p.width, q.width), height: m(p.height, q.height))
        s.pocket = 1 - smooth(0, 0.5, o)
        s.columns = o > 0.004 ? Double(max(1, composition.parts.count)) : 1
        s.gap = mix(-60, gap, smooth(0.40, 1, o))
        s.corner = mix(28, 18, o)
        s.seal = 1 - clamp(o, 0, 1)
        s.tear = CGPoint(x: tear.at.x + pullX.value, y: tear.at.y + pullY.value + slide.value)
        s.tearAmount = tear.value
        s.tearRadius = tear.radius
        s.pull = CGPoint(x: pullX.value, y: pullY.value)
        s.shock = shock

        if o <= 0.004 {
            s.pills.reserveCapacity(world.bodies.count * 16)
            for b in world.bodies {
                let tight = b.pocket ? strain : 0, scale = b.scale.value * (1 + Self.bulge * tight)
                let c = b.c1.rgb, c2 = b.c2.rgb
                let row: [Double] = [b.pos.x, b.pos.y + slide.value, cos(b.angle), sin(b.angle), scale, b.shape.kind, b.shape.half, b.shape.radius,
                                     c.0, c.1, c.2, c2.0, c2.1, c2.2, b.wrap, tight]
                s.pills += row.map { Float($0) }
            }
        } else {
            // Les autres s'écartent pour laisser la place.
            for b in world.bodies where b.id != hero?.id && o < 0.97 {
                let away = b.pos.x < p.midX ? -1.0 : 1.0
                let k = smooth(0, 1, o)
                s.sprites.append(Sprite(id: b.id, shape: b.shape, c1: b.c1, c2: b.c2,
                                        pos: CGPoint(x: b.pos.x + away * k * Double(geo.size.width) * 0.95, y: b.pos.y + k * 60),
                                        radius: b.R * (1 + 0.25 * k), axes: Axes(0, 0, b.angle + away * k * 0.9)))
            }
            if let h = hero, let shape = detail?.treatment.shape ?? Optional(h.shape) {
                let big = geo.heroR * heroScale(shape)
                let turn = calm ? 0 : 2 * Double.pi
                var from = h.angle.truncatingRemainder(dividingBy: 2 * .pi)
                if from > .pi { from -= 2 * .pi }
                s.sprites.append(Sprite(id: "hero", shape: h.shape, c1: h.c1, c2: h.c2,
                                        pos: CGPoint(x: m(h.pos.x, geo.hero.x), y: m(h.pos.y, geo.hero.y)), radius: mix(h.R, big, o),
                                        axes: Axes(turn * smooth(0.02, 0.98, o), 0, mix(from, heroAngle(shape), o)), open: max(0, crack.value)))
            }
        }

        if detail != nil {
            s.beadRadius = beads.radius
            s.beads = beads.beads.filter { $0.state == 1 || $0.state == 2 }.map { Picture.Spot(column: $0.column, x: $0.pos.x, y: $0.pos.y) }
            s.percents = beads.columns.indices.map { beads.percent($0) }
        }

        return s
    }
}
