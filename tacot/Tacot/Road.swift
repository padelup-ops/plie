import Foundation

// Le décor de Tacot : une route, un vieux tacot jaune, et quatre lieux qui racontent l'appli.
//   0. le départ, au lever du jour, devant une borne ;
//   1. l'annonce sur un grand panneau : un trait de lumière la lit, les phrases qui se contredisent s'allument, le STOP tombe ;
//   2. le péage : trois papiers sont tamponnés, la barrière se lève ;
//   3. la nuit, un poteau à trois flèches : une seule voiture garde la sienne.
// La caméra glisse d'un lieu à l'autre sous le doigt : c'est la voiture qui roule.

struct Road {
    var width = 390.0
    var height = 844.0
    /// La colonne où se joue la scène (toute la largeur, ou la moitié gauche de l'iPhone Duo ouvert).
    var focus: ClosedRange<Double> = 0...390
    /// La hauteur où les roues touchent la route.
    var ground = 470.0
    /// Le haut de la zone où le décor doit rester lisible (sous la barre d'état).
    var top = 60.0
    /// Le lieu regardé : 0, 1, 2, 3, ou entre deux pendant le glissement.
    var camera = 0.0
    /// Le temps qui passe, pour ce qui vit tout seul (nuages, moteur).
    var clock = 0.0
    /// Le temps écoulé depuis l'arrivée dans chaque lieu ; négatif : pas encore visité.
    var since: [Double] = [0, -1, -1, -1]

    /// Une échelle imposée (bandeau d'accueil) ; sinon le décor prend la place disponible.
    var scale: Double?
    /// Vrai pendant la présentation : les quatre lieux sont au bord de la route.
    var scenes = true
    /// Où commence le dégradé du ciel.
    var skyTop = 0.0
    /// La voiture s'en va par la droite, de 0 à 1.
    var leave = 0.0
    /// Une distance déjà parcourue, en points : la route défile sans que l'heure change.
    var travel = 0.0
    /// Un petit bond, quand on la touche.
    var hop = 0.0

    static let places = 4
    static let stopLands = 2.35
    static let gateOpens = 2.5
    static let winnerRises = 1.9

    private var fw: Double { focus.upperBound - focus.lowerBound }
    private var mid: Double { (focus.upperBound + focus.lowerBound) / 2 }
    /// L'échelle du décor : il tient dans la largeur et dans la hauteur disponibles.
    var unit: Double { scale ?? max(0.2, min(fw / 390, (ground - top) / 372)) }
    private var span: Double { width + fw * 0.4 }
    private var gone: Double { camera * span + travel }
    private var carX: Double { mid - 92 * unit }

    // MARK: L'heure

    private struct Hour { let top, low, far, near, grass, road: UInt32 }
    private static let hours = [
        Hour(top: 0x4F86D2, low: 0xFFDDB0, far: 0x93AED3, near: 0x6C9C94, grass: 0x4C8A5E, road: 0x3A434E),
        Hour(top: 0x3A82DA, low: 0xCFE9FB, far: 0x9AC0E6, near: 0x78B48C, grass: 0x539C5E, road: 0x3D4652),
        Hour(top: 0x46479A, low: 0xFFA763, far: 0x8E6FA3, near: 0x646B80, grass: 0x46664F, road: 0x343B47),
        Hour(top: 0x0A1533, low: 0x31539A, far: 0x223B70, near: 0x1A2F55, grass: 0x16303A, road: 0x1D242F),
    ]
    private func shade(_ key: KeyPath<Hour, UInt32>) -> UInt32 {
        let c = min(Double(Self.places - 1), max(0, camera)), i = min(Self.places - 2, Int(c))
        return Tint.mix(Self.hours[i][keyPath: key], Self.hours[i + 1][keyPath: key], Move.ease(c - Double(i)))
    }
    private var night: Double { Move.ease(Move.part(camera, 2.2, 0.8)) }

    // MARK: Tout dessiner

    func draw<B: Brush>(_ b: inout B) {
        sky(&b)
        hills(&b)
        land(&b)
        for i in 0..<(scenes ? Self.places : 0) {
            let x = mid + (Double(i) - camera) * span
            guard abs(x - mid) < width + 260 * unit else { continue }
            b.at(x, ground, scale: unit) { b in
                switch i {
                case 0: start(&b, since[0])
                case 1: billboard(&b, since[1])
                case 2: toll(&b, since[2])
                default: crossroads(&b, since[3])
                }
            }
        }
        let arrive = Move.spring(Move.part(clock, 0.15, 1.6) * 1.25, 0.55)
        let go = Move.clamp(leave), off = go * go * (width - carX + 180 * unit)
        let push = since[2] >= 0 ? 16 * Move.ease(Move.part(since[2], Self.gateOpens + 0.5, 0.7)) * (1 - Move.part(abs(camera - 2), 0, 0.5)) : 0
        let x = carX + (arrive - 1) * (carX + 160 * unit) + push * unit + off
        b.at(x, ground + (7 - hop) * unit, scale: unit) { Tacot.draw(&$0, roll: gone / unit / 28 + arrive * 9 + (push + off / unit) / 28, clock: clock, light: night, speed: 1 - Move.clamp(arrive) + go, bump: since[0] > Self.packed ? exp(-7 * (since[0] - Self.packed)) * sin((since[0] - Self.packed) * 22) : 0) }
        front(&b)
    }

    private func sky<B: Brush>(_ b: inout B) {
        b.fill(.box(0, 0, width, height), .fade([Tint(shade(\.top)), Tint(shade(\.low), at: 1)], Spot(0, skyTop), Spot(0, ground - 20 * unit)))
        // Les étoiles
        if night > 0.01 {
            for i in 0..<46 {
                let x = noise(i, 1) * width, y = skyTop + noise(i, 2) * (ground - 90 * unit - skyTop), size = 0.7 + noise(i, 3) * 1.3
                b.fill(.disc(x, y, size), .hex(0xFFFFFF, night * (0.45 + 0.4 * sin(clock * (0.6 + noise(i, 4)) + Double(i)))))
            }
        }
        // Le soleil descend, la lune monte
        let c = min(3, max(0, camera)), low = ground - 96 * unit
        let up = c < 1 ? Move.ease(c) : 1 - Move.ease((c - 1) / 1.4)
        let sun = Spot(focus.lowerBound + fw * Move.between(0.74, 0.62, Move.clamp(c - 1)), Move.between(low, top + 60 * unit, up) + max(0, c - 2) * 260 * unit)
        let hot = Tint.mix(0xFFF1C9, 0xFFD08A, Move.clamp(c - 1))
        b.fill(.disc(sun.x, sun.y, 150 * unit), .glow([Tint(hot, 0.75), Tint(hot, 0, at: 1)], sun, 150 * unit))
        b.fill(.disc(sun.x, sun.y, 34 * unit), .hex(hot))
        if night > 0 {
            let m = Spot(focus.lowerBound + fw * 0.16, top + (46 + 90 * (1 - night)) * unit)
            b.fill(.disc(m.x, m.y, 70 * unit), .glow([Tint(0xDCE7FF, 0.35 * night), Tint(0xDCE7FF, 0, at: 1)], m, 70 * unit))
            b.at(m.x, m.y, scale: unit, turn: 0.5) { b in
                b.fill(Outline(steps: [.move(Spot(4, -20)), .curve(Spot(-26, -20), Spot(-26, 20), Spot(4, 20)), .curve(Spot(-10, 11), Spot(-10, -11), Spot(4, -20)), .close]), .hex(0xF4F1E4, night))
            }
        }
        // Les nuages passent
        for i in 0..<4 {
            let wide = width + 260 * unit, drift = noise(i, 7) * wide + clock * (5 + 3 * noise(i, 8)) - camera * 60 * unit
            let x = (drift.truncatingRemainder(dividingBy: wide) + wide).truncatingRemainder(dividingBy: wide) - 130 * unit
            let y = top + (10 + noise(i, 9) * 120) * unit
            b.at(x, y, scale: unit * (0.7 + 0.5 * noise(i, 6)), alpha: 0.75 * (1 - 0.8 * night)) { b in
                b.fill(Outline(steps: [.box(-52, -8, 104, 20, 10), .oval(-34, -27, 42, 38), .oval(-6, -20, 36, 32)]), .fade([Tint(0xFFFFFF, 0.95), Tint(0xFFFFFF, 0.55, at: 1)], Spot(0, -27), Spot(0, 12)))
            }
        }
    }

    private func hills<B: Brush>(_ b: inout B) {
        ridge(&b, height: 92, wave: 230, speed: 0.10, seed: 0, low: shade(\.far), haze: 0.35)
        ridge(&b, height: 54, wave: 170, speed: 0.24, seed: 2, low: shade(\.near), haze: 0.15)
        // Des arbres au loin
        let step = 74 * unit, shift = gone * 0.42, first = Int((shift / step).rounded(.down)) - 1
        for i in first...(first + Int(width / step) + 3) {
            let x = Double(i) * step - shift + noise(i, 11) * 36 * unit, tall = 20 + noise(i, 12) * 22, base = ground - 26 * unit
            let leaf = Tint.mix(shade(\.near), shade(\.grass), 0.6)
            if noise(i, 13) > 0.5 { b.fill(.oval(x - 6 * unit, base - tall * 1.5 * unit, 12 * unit, tall * 1.6 * unit), .hex(leaf)) }
            else if noise(i, 13) > 0.18 {
                b.fill(.box(x - 1.5 * unit, base - 14 * unit, 3 * unit, 16 * unit), .hex(Tint.mix(leaf, 0x000000, 0.25)))
                b.fill(.disc(x, base - (12 + tall * 0.5) * unit, tall * 0.48 * unit), .hex(leaf))
            }
        }
    }

    private func ridge<B: Brush>(_ b: inout B, height tall: Double, wave: Double, speed: Double, seed: Double, low: UInt32, haze: Double) {
        let shift = gone * speed, base = ground - 18 * unit
        var o = Outline(steps: [.move(Spot(0, base + 40))])
        for i in 0...48 {
            let x = width * Double(i) / 48, w = (x + shift) / (wave * unit)
            let h = 0.55 + 0.28 * sin(w * 2.1 + seed) + 0.17 * sin(w * 4.7 + seed * 2.3)
            o.steps.append(.line(Spot(x, base - tall * unit * h)))
        }
        o.steps += [.line(Spot(width, base + 40)), .close]
        b.fill(o, .fade([Tint(low), Tint(Tint.mix(low, shade(\.low), haze), at: 1)], Spot(0, base - tall * unit), Spot(0, base)))
    }

    private func land<B: Brush>(_ b: inout B) {
        let grass = shade(\.grass), road = shade(\.road), u = unit
        b.fill(.box(0, ground - 28 * u, width, height), .fade([Tint(Tint.mix(grass, 0xFFFFFF, 0.10)), Tint(grass, at: 0.4), Tint(Tint.mix(grass, 0x000000, 0.35), at: 1)], Spot(0, ground - 28 * u), Spot(0, height)))
        b.fill(.box(0, ground - 13 * u, width, 48 * u), .hex(road))
        b.fill(.box(0, ground - 13 * u, width, 2.4 * u), .hex(0xFFFFFF, 0.75))
        b.fill(.box(0, ground + 31 * u, width, 4 * u), .hex(Tint.mix(road, 0x000000, 0.3)))
        b.stroke(.line(Spot(-90 * u, ground + 19 * u), Spot(width + 90 * u, ground + 19 * u)), .hex(0xFFFFFF, 0.85), 3 * u, dash: [34 * u, 26 * u], phase: gone)
    }

    /// Au premier plan : des touffes et des balises qui filent plus vite que la route.
    private func front<B: Brush>(_ b: inout B) {
        let step = 210 * unit, shift = gone * 1.25, first = Int((shift / step).rounded(.down)) - 1
        for i in first...(first + Int(width / step) + 3) {
            let x = Double(i) * step - shift + 60 * unit
            b.at(x, ground + 47 * unit, scale: unit) { b in
                b.fill(.box(-4.5, -31, 9, 34, 3), .hex(Tint.mix(0xFFFFFF, shade(\.road), 0.45 * night)))
                b.fill(.box(-4.5, -24, 9, 8, 0), .hex(0xC4202E))
            }
            b.at(x + 95 * unit, ground + 52 * unit, scale: unit) { b in
                for k in 0..<5 {
                    let lean = Double(k - 2) * 5
                    b.fill(.poly([Spot(lean - 3, 4), Spot(lean * 2.1, -13 - noise(k, i) * 7), Spot(lean + 3, 4)]), .hex(Tint.mix(shade(\.grass), 0x000000, 0.12)))
                }
            }
        }
    }

    // MARK: Les quatre lieux (origine : au milieu, au bord de la route)

    /// L'instant où la capture est prise, puis où elle tombe dans la malle.
    static let shutter = 1.75
    static let packed = 2.75

    private func start<B: Brush>(_ b: inout B, _ t: Double) {
        phone(&b, t)
        // La borne kilométrique, tête jaune
        let pop = Move.spring(t - 0.7)
        b.group(x: 138, y: -12, sx: 1, sy: max(0.001, pop), turn: 0, alpha: 1) { b in
            b.fill(.oval(-34, -5, 68, 10), .hex(0x000000, 0.18))
            b.fill(Outline(steps: [.move(Spot(-26, 0)), .line(Spot(-26, -50)), .curve(Spot(-26, -84), Spot(26, -84), Spot(26, -50)), .line(Spot(26, 0)), .close]), .fade([Tint(0xFFFFFF), Tint(0xDDE3E8, at: 1)], Spot(-26, 0), Spot(26, 0)))
            b.fill(Outline(steps: [.move(Spot(-26, -47)), .line(Spot(-26, -50)), .curve(Spot(-26, -84), Spot(26, -84), Spot(26, -50)), .line(Spot(26, -47)), .close]), .hex(0xFFC531))
            b.text(Land.home.miles ? "MILES" : "KM", Spot(0, -35), 12, .hex(0x55616D))
            b.text("0", Spot(0, -17), 25, .hex(0x12181F))
        }
    }

    /// Un téléphone montre l'annonce ; un éclair, et la capture s'envole vers la malle de la voiture.
    private func phone<B: Brush>(_ b: inout B, _ t: Double) {
        let come = Move.spring(t - 0.55, 0.7), snap = t - Self.shutter
        guard t > 0.55 else { return }
        b.at(44, -232 + (1 - come) * 90 + sin(clock * 1.3) * 3, turn: 0.10 - 0.03 * come, alpha: Move.part(t, 0.55, 0.2)) { b in
            b.fill(.box(-46, -88, 100, 184, 19), .hex(0x0A1533, 0.16))
            b.fill(.box(-50, -92, 100, 184, 19), .hex(0x12181F))
            b.at(0, 0) { screenshot(&$0) }
            b.fill(.box(-14, -83, 28, 7, 3.5), .hex(0x12181F))
            let flash = snap < 0 ? 0 : exp(-7 * snap)
            if flash > 0.01 { b.fill(.box(-45, -87, 90, 174, 14), .hex(0xFFFFFF, flash)) }
        }
        let fly = Move.part(snap, 0.12, Self.packed - Self.shutter - 0.12)
        if fly > 0, fly < 1 {
            let e = Move.ease(fly), end = Spot(-128, -146)
            b.at(Move.between(44, end.x, e), Move.between(-232, end.y, e) - sin(e * .pi) * 62, scale: Move.between(1, 0.16, e), turn: 0.07 - 0.9 * e) { b in
                b.fill(.box(-49, -91, 98, 182, 17), .hex(0xFFFFFF))
                screenshot(&b)
            }
        }
    }

    private func screenshot<B: Brush>(_ b: inout B) {
        b.fill(.box(-45, -87, 90, 174, 14), .hex(0xFFFFFF))
        b.fill(.box(-37, -66, 74, 52, 6), .fade([Tint(0xA9CBEF), Tint(0xDDEBF8, at: 1)], Spot(0, -66), Spot(0, -14)))
        b.at(0, -20, scale: 0.6) { oldCar(&$0) }
        b.text(Say.money(5200, Land.home), Spot(-37, 1), 17, .hex(0xC4202E), width: 72, lead: true)
        for (k, w) in [70.0, 54, 64, 38].enumerated() { b.fill(.box(-37, 16 + Double(k) * 11, w, 5, 2.5), .hex(0xCBD3DB)) }
        b.fill(.box(-37, 64, 74, 15, 7.5), .hex(0x1B4F9C))
    }

    /// La voiture de l'annonce, vue de côté.
    /// La voiture des annonces dessinées.
    static func old<B: Brush>(_ b: inout B) { Road().oldCar(&b) }

    private func oldCar<B: Brush>(_ b: inout B) {
        b.fill(Outline(steps: [.move(Spot(-56, 0)), .curve(Spot(-60, -22), Spot(-44, -22), Spot(-36, -24)), .curve(Spot(-24, -44), Spot(18, -46), Spot(28, -25)), .curve(Spot(54, -22), Spot(58, -18), Spot(56, 0)), .close]), .hex(0x5C6B7A))
        b.fill(Outline(steps: [.move(Spot(-28, -25)), .curve(Spot(-20, -38), Spot(-10, -39), Spot(-3, -39)), .line(Spot(-3, -25)), .close, .move(Spot(1, -25)), .line(Spot(1, -39)), .curve(Spot(12, -39), Spot(17, -35), Spot(21, -25)), .close]), .hex(0xCFE0F0))
        for x in [-33.0, 32] {
            b.fill(.disc(x, 0, 10), .hex(0x1F2730))
            b.fill(.disc(x, 0, 4.5), .hex(0xC9D2DA))
        }
    }

    private static var lines: [(String, Int)] {
        [(tr("Motorisation : essence"), 1), (Say.distance(82_000, Land.home), 2), (tr("Garantie 12 mois"), 0), (tr("MOTEUR DIESEL"), 1), (Say.distance(79_000, Land.home), 2), (tr("Acompte : {0}", Say.money(600, Land.home)), 3)]
    }

    private func billboard<B: Brush>(_ b: inout B, _ t: Double) {
        let left = -92.0, wide = 196.0, high = 236.0, bottom = -106.0, topY = bottom - high
        for x in [left + 34, left + wide - 40] { b.fill(.box(x, bottom - 4, 7, -bottom - 8), .fade([Tint(0x6F7A85), Tint(0x4A545E, at: 1)], Spot(x, 0), Spot(x + 7, 0))) }
        b.fill(.box(left - 5, topY - 5, wide + 10, high + 10, 13), .hex(0x2C343D))
        b.fill(.box(left, topY, wide, high, 9), .hex(0xFFFFFF))
        // La photo de l'annonce
        b.fill(.box(left + 10, topY + 10, wide - 20, 66, 6), .fade([Tint(0xA9CBEF), Tint(0xDDEBF8, at: 1)], Spot(0, topY + 10), Spot(0, topY + 76)))
        b.at(left + wide / 2, topY + 68, scale: 0.92) { oldCar(&$0) }
        b.text(tr("À SAISIR !"), Spot(left + 12, topY + 91), 17, .hex(0x12181F), width: 90, lead: true)
        b.text(Say.money(5200, Land.home), Spot(left + wide - 62, topY + 91), 17, .hex(0xC4202E), width: 60, lead: true)
        // Le trait de lumière descend ; ce qui se contredit s'allume derrière lui
        let first = topY + 114, row = 20.5, beam = Move.between(topY + 6, topY + high - 4, Move.ease(Move.part(t, 0.55, 1.45)))
        for (i, line) in Self.lines.enumerated() {
            let y = first + Double(i) * row, seen = t < 0 ? 0 : Move.part(beam, y - 2, 8)
            if line.1 > 0, seen > 0 {
                let mark: UInt32 = line.1 == 1 ? 0xFFC9C9 : line.1 == 2 ? 0xFFE08A : 0xFFC9C9
                b.fill(.box(left + 8, y - 9, (wide - 16) * seen, 18, 4), .hex(mark))
            }
            b.text(line.0, Spot(left + 14, y), 12.5, .hex(line.1 > 0 && seen > 0.5 ? 0x12181F : 0x55616D), width: wide - 30, lead: true)
        }
        if t > 0.5, t < 2.1 {
            let on = min(Move.part(t, 0.5, 0.15), 1 - Move.part(t, 1.95, 0.15))
            b.fill(.box(left, max(topY, beam - 46), wide, beam - max(topY, beam - 46)), .fade([Tint(0xFFC94A, 0), Tint(0xFFC94A, 0.45 * on, at: 1)], Spot(0, beam - 46), Spot(0, beam)))
            b.fill(.box(left - 9, beam - 1.6, wide + 18, 3.2, 1.6), .hex(0xFFB400, on))
        }
        // Le STOP tombe et secoue
        let fall = Move.part(t, Self.stopLands - 0.22, 0.22), after = t - Self.stopLands
        if fall > 0 {
            let shake = after > 0 ? exp(-6 * after) * sin(after * 46) : 0
            b.at(132, -10, turn: shake * 0.10) { b in
                if after > 0, after < 0.9 { dust(&b, after / 0.9) }
                b.at(0, -330 * (1 - fall * fall)) { b in
                    b.fill(.box(-3.5, -112, 7, 114, 2), .fade([Tint(0xB9C3CC), Tint(0x7E8994, at: 1)], Spot(-3.5, 0), Spot(3.5, 0)))
                    b.at(0, -130, scale: 1 + 0.12 * max(0, shake)) { Tacot.stop(&$0, 39) }
                }
            }
        }
    }

    private func dust<B: Brush>(_ b: inout B, _ p: Double) {
        for i in 0..<9 {
            let side = i % 2 == 0 ? 1.0 : -1.0, far = (10 + noise(i, 21) * 44) * Move.ease(min(1, p * 1.7))
            b.fill(.disc(side * far, -noise(i, 22) * 20 * p, (4 + noise(i, 23) * 8) * (0.5 + p)), .hex(0xE9E2D2, 0.7 * (1 - p)))
        }
    }

    private static var papers: [String] { [Law.of(Land.home).inspectionName, tr("Factures"), Law.of(Land.home).companyNumber.capitalizedFirst] }

    private func toll<B: Brush>(_ b: inout B, _ t: Double) {
        let open = Move.spring(t - Self.gateOpens, 0.6), free = Move.part(t, Self.gateOpens, 0.2)
        // La cabine
        b.fill(.box(82, -122, 74, 114, 5), .fade([Tint(0xF5F7F9), Tint(0xC9D2DA, at: 1)], Spot(82, 0), Spot(156, 0)))
        b.fill(.box(92, -106, 54, 46, 4), .fade([Tint(0x9CC4EA), Tint(0xD8EAF9, at: 1)], Spot(92, -106), Spot(146, -60)))
        b.fill(.box(82, -46, 74, 10), .hex(0x1B4F9C))
        b.fill(.box(76, -150, 86, 30, 7), .hex(0x1B4F9C))
        b.stroke(.box(79, -147, 80, 24, 5), .hex(0xFFFFFF), 1.6)
        b.text(tr("PÉAGE"), Spot(119, -134.5), 18, .hex(0xFFFFFF), width: 66)
        // Le feu, rouge puis vert
        b.fill(.box(66, -112, 14, 30, 5), .hex(0x1F2730))
        b.fill(.disc(73, -104, 4.6), .hex(0xFF4B4B, 1 - 0.8 * free))
        b.fill(.disc(73, -90, 4.6), .hex(0x4BE38A, 0.2 + 0.8 * free))
        if free > 0 { b.fill(.disc(73, -90, 18), .glow([Tint(0x4BE38A, 0.6 * free), Tint(0x4BE38A, 0, at: 1)], Spot(73, -90), 18)) }
        // La barrière
        b.fill(.box(62, -56, 14, 50, 3), .hex(0xFFC531))
        b.at(69, -50, turn: open * 1.32) { b in
            b.fill(.box(-92, -4.5, 98, 9, 4.5), .hex(0xFFFFFF))
            for i in 0..<5 { b.fill(.poly([Spot(-86 + Double(i) * 18, -4.5), Spot(-77 + Double(i) * 18, -4.5), Spot(-81 + Double(i) * 18, 4.5), Spot(-90 + Double(i) * 18, 4.5)]), .hex(0xC4202E)) }
            b.fill(.disc(0, 0, 7), .hex(0x2C343D))
        }
        // Trois papiers, trois coups de tampon
        for (i, name) in Self.papers.enumerated() {
            let begin = 0.35 + Double(i) * 0.6, come = Move.spring(t - begin, 0.6), x = [-104.0, -8, 88][i], lift = [0.0, -22, 0][i]
            guard t > begin else { continue }
            b.at(x, -232 + lift + (1 - come) * 70 + sin(clock * 1.5 + Double(i)) * 2.5, turn: [-0.07, 0.03, 0.08][i], alpha: Move.part(t, begin, 0.2)) { b in
                b.fill(.box(-40, -49, 84, 104, 7), .hex(0x000000, 0.14))
                b.fill(.box(-42, -52, 84, 104, 7), .hex(0xFFFFFF))
                b.fill(.box(-42, -52, 84, 19, 7), .hex(0xE4EBF5))
                b.text(name, Spot(0, -42), 10.5, .hex(0x1B4F9C), width: 74)
                for k in 0..<4 { b.fill(.box(-32, -22 + Double(k) * 11, [62.0, 48, 56, 34][k], 4.5, 2.2), .hex(0xCBD3DB)) }
                let hit = t - begin - 0.42
                if hit > 0 {
                    let big = 1 + 1.4 * exp(-13 * hit)
                    b.at(18, 28, scale: big, turn: -0.2, alpha: Move.part(hit, 0, 0.08)) { b in
                        b.fill(.disc(0, 0, 17), .hex(0x1C8A50))
                        b.stroke(.disc(0, 0, 13.6), .hex(0xFFFFFF), 1.4)
                        b.stroke(Outline(steps: [.move(Spot(-6.5, 0.5)), .line(Spot(-2, 5)), .line(Spot(7, -5))]), .hex(0xFFFFFF), 3)
                    }
                }
            }
        }
    }

    private static let arrows: [(String, Verdict)] = [("5 200 €", .stop), ("9 490 €", .careful), ("10 900 €", .fine)]

    private func crossroads<B: Brush>(_ b: inout B, _ t: Double) {
        b.fill(.oval(-16, -15, 56, 10), .hex(0x000000, 0.25))
        b.fill(.box(7.5, -322, 9, 312, 3), .fade([Tint(0xC3CCD5), Tint(0x77828D, at: 1)], Spot(7.5, 0), Spot(16.5, 0)))
        b.fill(.disc(12, -324, 7), .hex(0xFFC531))
        let choice = Move.ease(Move.part(t, Self.winnerRises, 0.5))
        for (i, arrow) in Self.arrows.enumerated() {
            let begin = 0.3 + Double(i) * 0.28, come = Move.spring(t - begin, 0.7), best = arrow.1 == .fine
            let y = [-282.0, -220, -156][i] + (best ? -4 * choice : 0)
            guard t > begin else { continue }
            let swing = (1 - come) * 1.1, droop = best ? 0 : choice * (i == 0 ? 0.16 : 0.09)
            b.group(x: 12, y: y, sx: (1 + (best ? 0.12 * choice : 0)) * max(0.05, come), sy: 1 + (best ? 0.12 * choice : 0), turn: droop - swing, alpha: best ? 1 : 1 - 0.42 * choice) { b in
                if best, choice > 0 { b.fill(.disc(62, 0, 125), .glow([Tint(0xFFE9A8, 0.45 * choice), Tint(0xFFE9A8, 0, at: 1)], Spot(62, 0), 125)) }
                // Une flèche de direction, dans le sens de la route
                let shape = Outline.poly([Spot(152, 0), Spot(128, -24), Spot(-26, -24), Spot(-26, 24), Spot(128, 24)])
                b.fill(shape, .hex(best ? 0x1B4F9C : 0xF4F6F8))
                b.stroke(.poly([Spot(146.5, 0), Spot(126, -20.5), Spot(-22.5, -20.5), Spot(-22.5, 20.5), Spot(126, 20.5)]), .hex(best ? 0xFFFFFF : 0x12181F), 2)
                b.at(-2, 0) { Tacot.sign(&$0, arrow.1, 14.5) }
                b.text(arrow.0, Spot(21, 0.5), 25, .hex(best ? 0xFFFFFF : 0x12181F), width: 104, lead: true)
            }
        }
    }

    /// Un hasard toujours pareil, pour que le décor ne change pas d'une image à l'autre.
    private func noise(_ i: Int, _ salt: Int) -> Double {
        let v = sin(Double(i) * 127.1 + Double(salt) * 311.7) * 43758.5453
        return v - v.rounded(.down)
    }
}

/// La voiture et les panneaux. Origine de la voiture : entre les roues, sur la route.
enum Tacot {
    static func draw<B: Brush>(_ b: inout B, roll: Double, clock: Double, light: Double = 0, speed: Double = 0, bump: Double = 0) {
        let hum = sin(clock * 21) * 0.5, lean = speed * -0.03
        b.fill(.oval(-88, -5, 180, 12), .hex(0x000000, 0.22))
        if light > 0.01 {
            b.fill(.poly([Spot(77, -62), Spot(330, -150), Spot(330, 26), Spot(77, -50)]), .fade([Tint(0xFFE58A, 0.75 * light), Tint(0xFFE58A, 0, at: 1)], Spot(77, -56), Spot(320, -60)))
        }
        // La fumée du pot
        for i in 0..<3 {
            let p = (clock * 0.55 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            b.fill(.disc(-97 - p * 34, -24 - p * 26, 3.5 + p * 9), .hex(0xFFFFFF, 0.55 * (1 - p)))
        }
        b.at(0, hum, turn: lean) { b in
            b.fill(.box(-99, -27, 24, 6, 3), .hex(0x4A545E))
            // La malle ficelée sur le toit
            b.group(x: -36, y: -128, sx: 1 + 0.10 * bump, sy: 1 - 0.22 * bump, turn: 0, alpha: 1) { b in
                b.fill(.box(-5.5, -29, 11, 6, 3), .hex(0x5E361A))
                b.fill(.box(-26, -24, 52, 24, 4), .fade([Tint(0xB9743F), Tint(0x8E5429, at: 1)], Spot(0, -24), Spot(0, 0)))
                for x in [-14.0, 10] { b.fill(.box(x, -24, 4, 24), .hex(0xF0D9B5)) }
            }
            b.fill(.box(-70, -130, 74, 4, 2), .hex(0x4A545E))
            // La carrosserie
            let body = Outline(steps: [.move(Spot(-74, -30)), .line(Spot(-74, -112)), .curve(Spot(-74, -123), Spot(-68, -128), Spot(-58, -128)), .line(Spot(-6, -128)),
                                       .curve(Spot(4, -128), Spot(9, -122), Spot(9, -112)), .line(Spot(12, -84)), .line(Spot(58, -81)), .curve(Spot(68, -80), Spot(72, -74), Spot(72, -64)), .line(Spot(72, -30)), .close])
            b.fill(body, .fade([Tint(0xFFD75A), Tint(0xFFC531, at: 0.45), Tint(0xEBA21A, at: 1)], Spot(0, -128), Spot(0, -30)))
            b.fill(.box(-74, -120, 83, 5), .hex(0xFFFFFF, 0.35))
            // Les vitres
            let glass = Ink.fade([Tint(0xBFE0F7), Tint(0xEAF6FE, at: 1)], Spot(-60, -112), Spot(0, -78))
            b.fill(.box(-62, -111, 27, 31, 6), glass)
            b.fill(.box(-30, -111, 29, 31, 6), glass)
            b.fill(.poly([Spot(-54, -80), Spot(-45, -111), Spot(-39, -111), Spot(-48, -80)]), .hex(0xFFFFFF, 0.55))
            b.fill(.poly([Spot(-20, -80), Spot(-11, -111), Spot(-7, -111), Spot(-16, -80)]), .hex(0xFFFFFF, 0.55))
            // La portière d'une autre couleur : un vrai tacot
            b.fill(.box(-31, -74, 32, 42, 4), .fade([Tint(0x6FA8DC), Tint(0x4A83BC, at: 1)], Spot(0, -74), Spot(0, -32)))
            b.fill(.box(-9, -66, 7, 3, 1.5), .hex(0xFFFFFF))
            // Le capot, ses ouïes et son pansement
            for x in [20.0, 30, 40] { b.fill(.box(x, -72, 4, 17, 2), .hex(0xC98410)) }
            b.at(57, -70, turn: -0.5) { b in
                b.fill(.box(-9, -3.4, 18, 6.8, 3.4), .hex(0xF5D8B8))
                b.fill(.box(-3, -3.4, 6, 6.8), .hex(0xE5BC92))
            }
            // Les ailes, le marchepied, les pare-chocs
            for x in [-48.0, 50] {
                b.fill(Outline(steps: [.move(Spot(x - 37, -24)), .curve(Spot(x - 36, -74), Spot(x + 36, -74), Spot(x + 37, -24)), .close]), .fade([Tint(0xF2A81C), Tint(0xC97F0C, at: 1)], Spot(0, -62), Spot(0, -24)))
            }
            b.fill(.box(-14, -31, 32, 7, 2), .hex(0x4A545E))
            b.fill(.box(-92, -40, 10, 14, 4), .hex(0xC3CCD5))
            b.fill(.box(84, -40, 10, 14, 4), .hex(0xC3CCD5))
            // Le phare rond
            if light > 0.01 { b.fill(.disc(76, -57, 34), .glow([Tint(0xFFE58A, 0.9 * light), Tint(0xFFE58A, 0, at: 1)], Spot(76, -57), 34)) }
            b.fill(.disc(75, -57, 12), .hex(0xE6EBF0))
            b.fill(.disc(77, -57, 8), .hex(Tint.mix(0xFFE9A8, 0xFFF6D2, light)))
        }
        for x in [-48.0, 50] { wheel(&b, x, roll) }
    }

    private static func wheel<B: Brush>(_ b: inout B, _ x: Double, _ roll: Double) {
        b.at(x, -26, turn: roll) { b in
            b.fill(.disc(0, 0, 26), .hex(0x1A2028))
            b.fill(.disc(0, 0, 18), .hex(0xF2EEE2))
            for k in 0..<6 { b.at(0, 0, turn: Double(k) * .pi / 3) { $0.fill(.box(-1.6, 5, 3.2, 12, 1.4), .hex(0xB9A98A)) } }
            b.fill(.disc(0, 0, 6.5), .hex(0xC4202E))
            b.fill(.disc(0, 0, 2.4), .hex(0xFFFFFF))
        }
    }

    static func stop<B: Brush>(_ b: inout B, _ r: Double) {
        func ring(_ r: Double) -> Outline { .poly((0..<8).map { let a = (Double($0) + 0.5) * .pi / 4; return Spot(cos(a) * r, sin(a) * r) }) }
        b.fill(ring(r * 1.082), .hex(0xC4202E))
        b.stroke(ring(r * 0.95), .hex(0xFFFFFF), r * 0.085)
        b.text("STOP", Spot(0, r * 0.02), r * 0.66, .hex(0xFFFFFF), width: r * 1.5)
    }

    static func sign<B: Brush>(_ b: inout B, _ v: Verdict, _ r: Double) {
        switch v {
        case .stop: stop(&b, r)
        case .careful:
            b.fill(.poly([Spot(0, -r), Spot(r * 1.08, r * 0.86), Spot(-r * 1.08, r * 0.86)]), .hex(0xC4202E))
            b.fill(.poly([Spot(0, -r * 0.5), Spot(r * 0.66, r * 0.62), Spot(-r * 0.66, r * 0.62)]), .hex(0xFFFFFF))
            b.fill(.box(-r * 0.09, -r * 0.18, r * 0.18, r * 0.46, r * 0.08), .hex(0x12181F))
            b.fill(.disc(0, r * 0.45, r * 0.1), .hex(0x12181F))
        case .fine:
            b.fill(.disc(0, 0, r), .hex(0xFFFFFF))
            b.fill(.disc(0, 0, r * 0.84), .hex(0x1C8A50))
            b.stroke(Outline(steps: [.move(Spot(-r * 0.4, r * 0.03)), .line(Spot(-r * 0.12, r * 0.32)), .line(Spot(r * 0.42, -r * 0.3))]), .hex(0xFFFFFF), r * 0.2)
        }
    }
}
