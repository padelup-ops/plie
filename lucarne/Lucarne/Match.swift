import Foundation

// MARK: - Les terrains

/// Ce qu'on trouve sur un terrain.
enum Kind: String, Decodable {
    /// Bas : se saute.
    case cone, hurdle, slider
    /// Haut : se contourne.
    case dummy, board, defender, chaser
    /// Le gardien du but adverse.
    case keeper
    /// Au sol : la boue freine, la flèche lance.
    case mud, boost
    /// Un joueur de l'équipe adverse, en match.
    case player
}

struct Actor: Decodable {
    let kind: Kind
    let x, y, x2, y2, w, h, speed, pause, phase, reach, dx, dy: Double
    let slide: Bool

    private enum Keys: String, CodingKey { case kind, x, y, x2, y2, w, h, speed, pause, phase, reach, dx, dy, slide }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        func number(_ key: Keys) -> Double { ((try? c.decodeIfPresent(Double.self, forKey: key)) ?? nil) ?? 0 }
        kind = try c.decode(Kind.self, forKey: .kind)
        x = number(.x); y = number(.y); x2 = number(.x2); y2 = number(.y2)
        w = number(.w); h = number(.h)
        speed = number(.speed); pause = number(.pause); phase = number(.phase); reach = number(.reach)
        dx = number(.dx); dy = number(.dy)
        slide = number(.slide) > 0
    }
}

/// Un terrain : un défi (parcours d'obstacles, fini dès que le ballon est dans le but) ou un match de coupe
/// (le ballon seul contre une équipe, pendant `duration` secondes).
///
/// Repère : x en travers du terrain (0 au milieu), y vers le but adverse (0 derrière soi, `length` sur la ligne de but).
struct Level: Decodable, Identifiable {
    let id: String
    let world: Int
    let fr: String
    let en: String
    let tipFr: String?
    let tipEn: String?
    let width: Double
    let length: Double
    /// Demi-largeur du but.
    let goal: Double
    let actors: [Actor]
    let mode: String?
    let duration: Double?
    let press: Int?
    let zone: Double?
    /// Défis : les temps des trois et des deux étoiles.
    let gold: Double?
    let silver: Double?
    /// Matchs : les couleurs du maillot et du short adverses (« RRGGBB »).
    let kit: String?
    let shorts: String?

    var duel: Bool { mode == "match" }
    var name: String { Lang.text(fr, en) }
    var tip: String? {
        guard let tipFr, let tipEn else { return nil }
        return Lang.text(tipFr, tipEn)
    }

    /// Les étoiles d'un défi terminé en `time` secondes.
    func stars(time: Double) -> Int {
        if time <= (gold ?? 0) { return 3 }
        if time <= (silver ?? 0) { return 2 }
        return 1
    }

    /// Les étoiles d'un match : une pour la victoire, deux avec deux buts d'écart, trois avec trois.
    static func stars(margin: Int) -> Int { max(0, min(3, margin)) }
}

enum Levels {
    private struct File: Decodable {
        let cup: [Level]
        let drills: [Level]
    }

    private static let file: File = {
        guard let url = Bundle.main.url(forResource: "Levels", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else { return File(cup: [], drills: []) }
        return file
    }()

    /// Les douze adversaires de la coupe, du plus faible au plus fort.
    static let cup = file.cup
    /// Les défis, rangés par stade (six par stade).
    static let drills = file.drills
    /// Ce qui se joue sans le Pass.
    static let freeCup = 4
    static let freeDrills = 12
    static let maxStars = (cup.count + drills.count) * 3

    static func named(_ id: String) -> Level? { cup.first { $0.id == id } ?? drills.first { $0.id == id } }
}

// MARK: - La partie

/// L'état d'un acteur qui bouge.
struct ActorState {
    var x = 0.0
    var y = 0.0
    /// Délai avant de pouvoir retoucher le ballon.
    var cool = 0.0
    /// Joueur : 0 debout, 1 en plein tacle, 2 à terre. Gardien : 0 debout, 1 plongeon, 2 à terre, 3 ballon en main.
    /// Défenseur et tacleur des défis : 1 quand il avance.
    var mode = 0
    var timer = 0.0
    /// La direction dans laquelle il regarde.
    var fx = 0.0
    var fy = -1.0
    var vx = 0.0
    var vy = 0.0
    /// Pendant un tacle : la plus petite distance au ballon (-1 s'il l'a touché).
    var closest = 9.0
}

/// Toute la physique du jeu. C'est le même calcul que tools/sim.py, qui sert à vérifier les terrains :
/// ce qui change ici doit changer là-bas.
struct Match {
    static let dt = 1.0 / 60
    static let ball = 0.45
    static let gravity = 20.0
    static let jump = 7.0
    /// Vitesse maximale en roulant (les flèches font aller plus vite).
    static let top = 10.0
    static let drag = 0.5
    static let mudDrag = 3.6
    static let brake = 1.1
    static let pushMin = 3.5
    static let pushMax = 7.5
    /// Part de l'élan qui reste quand le ballon est en l'air.
    static let air = 0.4
    /// Temps minimal entre deux glissements du doigt.
    static let rest = 0.22
    /// Au-dessus de cette hauteur, le ballon passe par-dessus ce qui est bas.
    static let low = 0.5
    static let boost = 13.5
    static let kick = 9.0
    static let turn = 16.0
    static let lunge = 9.5
    /// Un tacle qui passe à moins de ça sans toucher : esquive de justesse.
    static let near = 1.2

    enum State: Int { case ready, play, goal, over }

    enum Action {
        case jump
        /// Direction (dx, dy) de longueur 1, force de 0 à 1.
        case swipe(dx: Double, dy: Double, power: Double)
    }

    enum Event {
        case swipe, jump, land, bump, post, boost, kick, tackle, slide, dodge, dive, caught, thrown, goal, conceded, whistle, kickoff
    }

    let level: Level
    let width: Double
    let length: Double
    let goal: Double
    let duel: Bool
    let duration: Double
    let press: Int
    let zone: Double

    var t = 0.0
    var clock = 0.0
    var state = State.ready
    var x: Double
    var y: Double
    var vx = 0.0
    var vy = 0.0
    var h = 0.0
    var vh = 0.0
    /// Numéro du gardien qui tient le ballon, ou -1.
    var held = -1
    var cool = 0.0
    var st: [ActorState]
    var kicks = 0
    var throwCount = 0
    var mine = 0
    var theirs = 0
    var pause = 0.0
    var dodges = 0
    /// 1 : ballon dans le but adverse, -1 : dans le sien.
    var net = 0
    var events: [Event] = []

    init(level: Level) {
        self.level = level
        width = level.width
        length = level.length
        goal = level.goal
        duel = level.duel
        duration = level.duration ?? 0
        press = level.press ?? 2
        zone = level.zone ?? 5
        x = 0
        y = level.duel ? level.length / 2 : 3
        st = level.actors.map { actor in
            var s = ActorState()
            if actor.kind == .keeper {
                s.y = level.length - 0.9
                s.fx = 1
                s.fy = 0
            } else {
                s.x = actor.x
                s.y = actor.y
            }
            return s
        }
    }

    static func radius(_ kind: Kind) -> Double {
        switch kind {
        case .cone: return 0.38
        case .dummy: return 0.45
        case .slider: return 0.6
        case .keeper: return 0.62
        default: return 0.55
        }
    }

    var live: Bool { state == .ready || state == .play }

    // MARK: Un soixantième de seconde

    mutating func step(_ action: Action?) {
        t += Match.dt
        if action != nil, state == .ready { state = .play }
        if state == .goal {
            pause -= Match.dt
            if pause <= 0 { kickoff() }
        }
        if state == .play {
            clock += Match.dt
            if duel, clock >= duration {
                state = .over
                events.append(.whistle)
            }
        }
        let live = self.live

        // Le geste du joueur
        if cool > 0 { cool -= Match.dt }
        if let action, state == .play, held < 0 {
            switch action {
            case .jump:
                if h <= 0.02 {
                    vh = Match.jump
                    events.append(.jump)
                }
            case .swipe(let dx, let dy, let power):
                if cool <= 0 {
                    let gain = h <= 0.02 ? 1.0 : Match.air
                    let push = (Match.pushMin + (Match.pushMax - Match.pushMin) * power) * gain
                    let before = hypot(vx, vy)
                    vx += dx * push
                    vy += dy * push
                    // Le doigt ne fait pas dépasser la vitesse maximale (mais ne freine pas un ballon lancé par une flèche).
                    let after = hypot(vx, vy)
                    let limit = max(Match.top, before)
                    if after > limit {
                        vx *= limit / after
                        vy *= limit / after
                    }
                    cool = Match.rest
                    events.append(.swipe)
                }
            }
        }

        let ground = h <= 0.02 && vh <= 0
        if held < 0 {
            if !ground {
                vh -= Match.gravity * Match.dt
                h += vh * Match.dt
                if h <= 0 {
                    h = 0
                    if vh < -5 {
                        vh = -vh * 0.3
                        events.append(.land)
                    } else {
                        vh = 0
                    }
                }
            }
            if ground {
                var drag = Match.drag
                for a in level.actors {
                    if a.kind == .mud, Match.inside(a, x, y) {
                        drag = Match.mudDrag
                    } else if a.kind == .boost, Match.inside(a, x, y) {
                        let along = vx * a.dx + vy * a.dy
                        if along < Match.boost {
                            let gain = min(Match.boost - along, 60 * Match.dt)
                            vx += a.dx * gain
                            vy += a.dy * gain
                            if along < Match.boost - 4 { events.append(.boost) }
                        }
                    }
                }
                let speed = hypot(vx, vy)
                if speed > 0 {
                    let slower = max(0, speed * exp(-drag * Match.dt) - Match.brake * Match.dt)
                    vx *= slower / speed
                    vy *= slower / speed
                }
            }
            x += vx * Match.dt
            y += vy * Match.dt
        }

        // Les acteurs
        let chasing = duel ? pressers() : []
        for i in level.actors.indices {
            let a = level.actors[i]
            var s = st[i]
            if s.cool > 0 { s.cool -= Match.dt }
            switch a.kind {
            case .player:
                player(i, a, &s, live: live, chasing: chasing)
            case .defender, .slider:
                let p = Match.ping(a, t)
                s.x = p.x
                s.y = p.y
                if p.moving {
                    s.fx = p.fx
                    s.fy = p.fy
                }
                s.mode = p.moving ? 1 : 0
                if held < 0, live, s.cool <= 0, a.kind == .defender || h < Match.low {
                    let dx = x - s.x, dy = y - s.y
                    let reach = Match.radius(a.kind) + Match.ball
                    if dx * dx + dy * dy < reach * reach {
                        if a.kind == .defender {
                            clear(dx, dy)
                        } else {
                            // Le tacle emporte le ballon dans le sens de la glissade.
                            vx = p.fx * 7.5
                            vy = p.fy * 7.5 - 3.0
                            vh = 4.0
                            h = max(h, 0.03)
                            kicks += 1
                            events.append(.tackle)
                        }
                        s.cool = 0.9
                    }
                }
            case .chaser:
                var tx = a.x, ty = a.y
                if s.cool <= 0, live, hypot(x - a.x, y - a.y) < a.reach {
                    tx = x
                    ty = y
                }
                let dx = tx - s.x, dy = ty - s.y
                let dist = hypot(dx, dy)
                s.mode = 0
                if dist > 0.05, s.cool <= 0.4 {
                    let move = min(dist, a.speed * Match.dt)
                    s.x += dx / dist * move
                    s.y += dy / dist * move
                    s.fx = dx / dist
                    s.fy = dy / dist
                    s.mode = 1
                }
                if held < 0, live, s.cool <= 0 {
                    let bx = x - s.x, by = y - s.y
                    let reach = Match.radius(.chaser) + Match.ball
                    if bx * bx + by * by < reach * reach {
                        clear(bx, by)
                        s.cool = 1.3
                    }
                }
            case .keeper:
                keeper(i, a, &s)
            case .cone, .dummy:
                if held < 0, a.kind == .dummy || h < Match.low {
                    _ = bounce(a.x, a.y, Match.radius(a.kind), 0.55)
                }
            case .board, .hurdle:
                if held < 0, a.kind == .board || h < Match.low { box(a) }
            case .mud, .boost:
                break
            }
            st[i] = s
        }

        // Les bords du terrain et les buts
        guard held < 0 else { return }
        let half = width / 2 - Match.ball
        if net != 0 {
            // Le ballon finit sa course dans le filet.
            vx *= 0.9
            vy *= 0.9
            let side = goal - Match.ball
            x = max(-side, min(side, x))
            if net > 0 { y = min(y, length + 2.0) } else { y = max(y, -2.0) }
            return
        }
        if x < -half {
            x = -half
            if vx < 0 {
                if vx < -3 { events.append(.bump) }
                vx = -vx * 0.55
            }
        } else if x > half {
            x = half
            if vx > 0 {
                if vx > 3 { events.append(.bump) }
                vx = -vx * 0.55
            }
        }
        // Le but adverse, en haut
        if bounce(-goal, length, 0.16, 0.7) { events.append(.post) }
        if bounce(goal, length, 0.16, 0.7) { events.append(.post) }
        if y > length - Match.ball, abs(x) > goal || !live {
            y = length - Match.ball
            if vy > 0 {
                if vy > 3 { events.append(.bump) }
                vy = -vy * 0.55
            }
        }
        if live, y > length + Match.ball * 0.6, abs(x) < goal {
            net = 1
            mine += 1
            events.append(.goal)
            if duel {
                state = .goal
                pause = 2.2
            } else {
                state = .over
            }
        }
        // Son propre but, en bas (en match seulement)
        if duel {
            if bounce(-goal, 0, 0.16, 0.7) { events.append(.post) }
            if bounce(goal, 0, 0.16, 0.7) { events.append(.post) }
        }
        if y < Match.ball, !duel || abs(x) > goal || !live {
            y = Match.ball
            if vy < 0 {
                if vy < -3 { events.append(.bump) }
                vy = -vy * 0.55
            }
        }
        if duel, live, y < -Match.ball * 0.6, abs(x) < goal {
            net = -1
            theirs += 1
            state = .goal
            pause = 2.2
            events.append(.conceded)
        }
    }

    // MARK: Les morceaux

    private static func inside(_ a: Actor, _ px: Double, _ py: Double) -> Bool {
        abs(px - a.x) <= a.w / 2 && abs(py - a.y) <= a.h / 2
    }

    /// Position d'un acteur qui fait des allers-retours entre (x, y) et (x2, y2), avec une pause à chaque bout.
    static func ping(_ a: Actor, _ t: Double) -> (x: Double, y: Double, fx: Double, fy: Double, moving: Bool) {
        let dx = a.x2 - a.x, dy = a.y2 - a.y
        let dist = hypot(dx, dy)
        if dist < 1e-6 || a.speed <= 0 { return (a.x, a.y, 0, -1, false) }
        let leg = dist / a.speed
        let cycle = 2 * (leg + a.pause)
        let u = (t + a.phase * cycle).truncatingRemainder(dividingBy: cycle)
        let k: Double, way: Double, moving: Bool
        if u < leg {
            k = u / leg; way = 1; moving = true
        } else if u < leg + a.pause {
            k = 1; way = 1; moving = false
        } else if u < 2 * leg + a.pause {
            k = 1 - (u - leg - a.pause) / leg; way = -1; moving = true
        } else {
            k = 0; way = -1; moving = false
        }
        return (a.x + dx * k, a.y + dy * k, way * dx / dist, way * dy / dist, moving)
    }

    /// L'engagement : le ballon au centre, chacun à son poste.
    private mutating func kickoff() {
        state = .play
        net = 0
        x = 0
        y = length / 2
        vx = 0; vy = 0; h = 0; vh = 0
        held = -1
        for i in level.actors.indices {
            let a = level.actors[i]
            var s = ActorState()
            if a.kind == .keeper {
                s.y = length - 0.9
                s.fx = 1
                s.fy = 0
            } else {
                s.x = a.x
                s.y = a.y
                s.cool = 0.8
            }
            st[i] = s
        }
        events.append(.kickoff)
    }

    /// Les joueurs debout les plus proches du ballon : ce sont eux qui lui courent après, les autres gardent leur poste.
    private func pressers() -> [Int] {
        var near: [(d: Double, i: Int)] = []
        for i in level.actors.indices where level.actors[i].kind == .player && st[i].mode == 0 {
            let dx = x - st[i].x, dy = y - st[i].y
            near.append((dx * dx + dy * dy, i))
        }
        near.sort { $0.d < $1.d || ($0.d == $1.d && $0.i < $1.i) }
        return near.prefix(press).map { $0.i }
    }

    /// Un joueur de l'équipe adverse.
    private mutating func player(_ i: Int, _ a: Actor, _ s: inout ActorState, live: Bool, chasing: [Int]) {
        var dx = x - s.x, dy = y - s.y
        var dist = hypot(dx, dy)
        if s.mode == 1 {
            // Le tacle : il glisse tout droit en ralentissant. Bas, donc sautable.
            let slow = exp(-2.4 * Match.dt)
            s.vx *= slow
            s.vy *= slow
            s.x += s.vx * Match.dt
            s.y += s.vy * Match.dt
            s.timer -= Match.dt
            if dist < s.closest { s.closest = dist }
            if live, held < 0, s.cool <= 0, h < Match.low, dist < Match.radius(.player) + Match.ball + 0.1 {
                // Il emporte le ballon dans le sens de la glissade, et vers le but du joueur.
                vx = s.fx * 6.0
                vy = s.fy * 6.0 - 4.5
                vh = 4.0
                h = max(h, 0.03)
                kicks += 1
                s.cool = 1.0
                s.closest = -1
                events.append(.tackle)
            }
            if s.timer <= 0 {
                if live, s.closest >= 0, s.closest < Match.near {
                    dodges += 1
                    events.append(.dodge)
                }
                s.mode = 2
                s.timer = 0.9
                s.vx = 0
                s.vy = 0
            }
            return
        }
        if s.mode == 2 {
            s.timer -= Match.dt
            if s.timer <= 0 {
                s.mode = 0
                s.cool = max(s.cool, 0.25)
            }
            return
        }
        // Debout : il presse le ballon ou revient à son poste (qui suit un peu le ballon).
        let hx = a.x + x * 0.2
        let hy = max(7.0, min(length - 5.0, a.y + (y - length / 2) * 0.35))
        let wants = live && s.cool <= 0.4 && (chasing.contains(i) || hypot(x - hx, y - hy) < zone)
        var pace = a.speed
        var tx = hx, ty = hy
        if wants {
            tx = x + vx * 0.25
            ty = y + vy * 0.25
            // Le dernier des presseurs coupe la route vers l'arrière au lieu de courir dans le dos du ballon.
            if chasing.count > 1, chasing.last == i { ty -= 2.5 }
        } else {
            pace *= 0.7
        }
        let gx = tx - s.x, gy = ty - s.y
        let gap = hypot(gx, gy)
        var wx = 0.0, wy = 0.0
        if gap > 0.15 {
            wx = gx / gap * pace
            wy = gy / gap * pace
        }
        var ax = wx - s.vx, ay = wy - s.vy
        let need = hypot(ax, ay)
        let most = Match.turn * Match.dt
        if need > most {
            ax *= most / need
            ay *= most / need
        }
        s.vx += ax
        s.vy += ay
        s.x += s.vx * Match.dt
        s.y += s.vy * Match.dt
        let run = hypot(s.vx, s.vy)
        if run > 0.3 {
            s.fx = s.vx / run
            s.fy = s.vy / run
        }
        if !live || held >= 0 || s.cool > 0 { return }
        dx = x - s.x
        dy = y - s.y
        dist = hypot(dx, dy)
        if dist < Match.radius(.player) + Match.ball, h < 1.5 {
            shoot(dx)
            s.cool = 1.1
            return
        }
        // Le tacle glissé : à bonne distance, ballon au sol, il se jette vers l'endroit où le ballon sera.
        if wants, a.slide, h < 0.3, dist > 1.5, dist < 3.1 {
            let px = x + vx * 0.22 - s.x, py = y + vy * 0.22 - s.y
            let far = max(1e-6, hypot(px, py))
            s.fx = px / far
            s.fy = py / far
            s.vx = s.fx * Match.lunge
            s.vy = s.fy * Match.lunge
            s.mode = 1
            s.timer = 0.5
            s.closest = dist
            s.cool = 0
            events.append(.slide)
        }
    }

    /// Un joueur adverse frappe le ballon vers le but du joueur, en cloche.
    private mutating func shoot(_ dx: Double) {
        let aim = max(-(goal - 1.0), min(goal - 1.0, x * 0.4 + dx))
        let gx = aim - x, gy = -y
        let far = max(1e-6, hypot(gx, gy))
        vx = gx / far * Match.kick
        vy = gy / far * Match.kick
        vh = 5.5
        h = max(h, 0.03)
        kicks += 1
        events.append(.kick)
    }

    /// Un défenseur des défis dégage le ballon : loin du but, en cloche.
    private mutating func clear(_ dx: Double, _ dy0: Double) {
        let dy = dy0 - 1.3
        let dist = max(1e-6, hypot(dx, dy))
        vx = dx / dist * Match.kick
        vy = min(-4.0, dy / dist * Match.kick)
        vh = 5.5
        h = max(h, 0.03)
        kicks += 1
        events.append(.kick)
    }

    /// Le ballon rebondit sur un rond immobile. Rend vrai si le choc était franc.
    private mutating func bounce(_ cx: Double, _ cy: Double, _ radius: Double, _ spring: Double) -> Bool {
        let dx = x - cx, dy = y - cy
        let reach = radius + Match.ball
        let d2 = dx * dx + dy * dy
        if d2 >= reach * reach || d2 < 1e-9 { return false }
        let dist = d2.squareRoot()
        let nx = dx / dist, ny = dy / dist
        x = cx + nx * reach
        y = cy + ny * reach
        let into = vx * nx + vy * ny
        if into < 0 {
            vx -= (1 + spring) * into * nx
            vy -= (1 + spring) * into * ny
            if into < -3 { events.append(.bump) }
            return into < -1.5
        }
        return false
    }

    /// Le ballon rebondit sur un rectangle immobile (panneau, haie).
    private mutating func box(_ a: Actor) {
        let hw = a.w / 2, hh = a.h / 2
        let px = max(a.x - hw, min(a.x + hw, x))
        let py = max(a.y - hh, min(a.y + hh, y))
        let dx = x - px, dy = y - py
        let d2 = dx * dx + dy * dy
        if d2 >= Match.ball * Match.ball { return }
        var nx = 0.0, ny = 0.0, dist = 0.0
        if d2 < 1e-9 {
            // Le centre est dans le rectangle : on ressort par le côté le plus proche.
            let left = x - (a.x - hw), right = (a.x + hw) - x
            let down = y - (a.y - hh), up = (a.y + hh) - y
            let least = min(left, right, down, up)
            if least == down {
                ny = -1; dist = -down
            } else if least == up {
                ny = 1; dist = -up
            } else if least == left {
                nx = -1; dist = -left
            } else {
                nx = 1; dist = -right
            }
        } else {
            dist = d2.squareRoot()
            nx = dx / dist
            ny = dy / dist
        }
        x += nx * (Match.ball - dist)
        y += ny * (Match.ball - dist)
        let into = vx * nx + vy * ny
        if into < 0 {
            vx -= 1.55 * into * nx
            vy -= 1.55 * into * ny
            if into < -3 { events.append(.bump) }
        }
    }

    /// Le gardien : il suit le ballon sur sa ligne, plonge, attrape et relance.
    private mutating func keeper(_ i: Int, _ a: Actor, _ s: inout ActorState) {
        let line = length - 0.9
        let span = goal - 0.5
        s.y = line
        if s.mode == 3 {
            x = s.x
            y = line - 0.5
            h = 0.9
            vx = 0; vy = 0; vh = 0
            s.timer -= Match.dt
            if s.timer <= 0 {
                // La relance : loin devant, d'un côté puis de l'autre.
                let side = throwCount % 2 == 0 ? 1.0 : -1.0
                throwCount += 1
                held = -1
                vx = side * 3.0
                vy = -10.5
                vh = 6.5
                s.mode = 0
                s.cool = 1.2
                events.append(.thrown)
            }
            return
        }
        if s.mode == 1 {
            s.x = max(-span, min(span, s.x + s.fx * a.speed * 2.2 * Match.dt))
            s.timer -= Match.dt
            if s.timer <= 0 {
                s.mode = 2
                s.timer = 1.0
            }
        } else if s.mode == 2 {
            s.timer -= Match.dt
            if s.timer <= 0 { s.mode = 0 }
        } else {
            let near = live && y > length - 16
            let aim = near ? max(-span, min(span, x + vx * 0.25)) : 0.0
            let gap = aim - s.x
            let move = min(abs(gap), a.speed * Match.dt)
            if abs(gap) > 0.02 { s.x += gap > 0 ? move : -move }
            // Le plongeon : le ballon arrive vite et il est trop loin pour être rejoint en marchant.
            if near, s.cool <= 0, vy > 3, line - y < 3.5, y < line {
                let landing = x + vx * (line - y) / vy
                if abs(landing - s.x) > 0.9, abs(landing) < goal + 0.5 {
                    s.mode = 1
                    s.timer = 0.28
                    s.fx = landing > s.x ? 1 : -1
                    events.append(.dive)
                }
            }
        }
        // L'arrêt : debout il attrape à toute hauteur, à terre seulement les ballons au sol.
        if held < 0, live, s.cool <= 0, s.mode != 2 || h < Match.low {
            let dx = x - s.x, dy = y - line
            let reach = Match.radius(.keeper) + Match.ball + (s.mode == 1 ? 0.25 : 0)
            if dx * dx + dy * dy < reach * reach {
                held = i
                s.mode = 3
                s.timer = 0.55
                kicks += 1
                events.append(.caught)
            }
        }
    }
}

// MARK: - Le robot

/// Un joueur automatique : il sert aux captures d'écran et au match qu'on voit tourner derrière le menu.
/// Il essaie chaque plan (une courte suite de gestes) sur une copie de la partie et joue le meilleur,
/// comme le robot de tools/sim.py.
struct Bot {
    private typealias Plan = [(wait: Int, action: Match.Action)]

    private static let directions: [(dx: Double, dy: Double)] = (0..<16).map { k in
        (sin(Double(k) * Double.pi / 8), cos(Double(k) * Double.pi / 8))
    }
    private static let ahead: [(dx: Double, dy: Double)] = [0, 1, 15, 2, 14].map { directions[$0] }

    private static let plans: [Plan] = {
        var all: [Plan] = [[], [(0, .jump)]]
        for d in directions {
            for power in [0.25, 1.0] { all.append([(0, .swipe(dx: d.dx, dy: d.dy, power: power))]) }
        }
        // Un élan puis un saut : pour les haies, les tacles et le gardien à terre.
        for d in ahead {
            for wait in [6, 16, 28] { all.append([(0, .swipe(dx: d.dx, dy: d.dy, power: 1)), (wait, .jump)]) }
        }
        return all
    }()

    /// Moins il est doué, plus il laisse de temps entre deux décisions.
    var every = 15
    var horizon = 70
    private var frame = 0
    private var queue: [Int: Match.Action] = [:]

    init(every: Int = 15, horizon: Int = 70) {
        self.every = every
        self.horizon = horizon
    }

    private func worth(_ match: Match, _ plan: Plan) -> Double {
        var trial = match
        trial.events = []
        let before = trial.kicks
        for i in 0..<horizon {
            trial.step(plan.first { $0.wait == i }?.action)
            if trial.net > 0 { return 2000 - Double(i) }
            if trial.net < 0 { return -2000 + Double(i) }
        }
        var score = trial.y + 0.2 * max(-6, min(10, trial.vy))
        score -= 30 * Double(trial.kicks - before)
        if trial.held >= 0 { score -= 30 }
        if trial.y > trial.length - 14 { score -= 0.6 * max(0, abs(trial.x) - (trial.goal - 1)) }
        return score
    }

    /// Le geste à faire à cette image (à appeler une fois par pas de la partie).
    mutating func action(for match: Match) -> Match.Action? {
        defer { frame += 1 }
        if match.state == .goal || match.state == .over {
            queue = [:]
            return nil
        }
        if frame % every == 0, match.held < 0, queue.isEmpty {
            var best: Plan = []
            var value = -Double.infinity
            for plan in Bot.plans {
                var v = worth(match, plan)
                if plan.isEmpty { v += 0.15 }
                if v > value {
                    best = plan
                    value = v
                }
            }
            for item in best { queue[frame + item.wait] = item.action }
        }
        if let action = queue.removeValue(forKey: frame) { return action }
        if match.state == .ready, queue.isEmpty { return .swipe(dx: 0, dy: 1, power: 0.6) }
        return nil
    }
}
