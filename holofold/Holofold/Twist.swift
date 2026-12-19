import QuartzCore
import SceneKit
import SwiftUI
import UIKit
import simd

// MARK: - Le cube casse-tête
//
// Un cube de 3 × 3 × 3 pièces posé sur le pli. Chaque tranche tourne d'un quart de tour ; le but est de rendre à
// chaque face une seule couleur. Un pavé, sur la moitié à plat, montre la face de devant : on glisse le doigt le long
// d'une ligne ou d'une colonne pour la tourner, et quatre flèches font basculer le cube entier pour voir les autres
// faces. Trois boutons : mélanger, remettre en ordre, démonter (les pièces s'écartent pour montrer l'intérieur).
//
// « Remettre en ordre » ne cherche pas une solution : il défait, à l'envers, tous les tours faits depuis que le cube
// était en ordre. Le résultat est le même, et c'est dit comme ça dans l'app.

/// Un tour : une tranche (ou le cube entier) qui fait un quart de tour.
struct TwistMove: Equatable {
    /// L'axe : 0 (de gauche à droite), 1 (de bas en haut), 2 (d'arrière en avant).
    var axis: Int
    /// La tranche le long de cet axe : -1, 0 ou 1. Rien : le cube entier.
    var layer: Int?
    /// Le sens : 1 (sens direct autour de l'axe) ou -1.
    var way: Int

    var inverse: TwistMove { TwistMove(axis: axis, layer: layer, way: -way) }
}

/// Une des vingt-six pièces : d'où elle vient, où elle est, et vers où pointent ses trois axes d'origine.
struct TwistCubie: Equatable {
    let home: SIMD3<Int>
    var at: SIMD3<Int>
    var x: SIMD3<Int>
    var y: SIMD3<Int>
    var z: SIMD3<Int>
}

/// L'état du cube. Rien d'autre que des entiers : un tour est exact, et mille tours aussi.
struct TwistState: Equatable {
    private(set) var cubies: [TwistCubie] = []

    init() {
        for x in -1...1 {
            for y in -1...1 {
                for z in -1...1 where !(x == 0 && y == 0 && z == 0) {
                    let place = SIMD3<Int>(x, y, z)
                    cubies.append(TwistCubie(home: place, at: place, x: SIMD3<Int>(1, 0, 0), y: SIMD3<Int>(0, 1, 0), z: SIMD3<Int>(0, 0, 1)))
                }
            }
        }
    }

    /// Un vecteur après un quart de tour autour d'un axe. Sens direct : l'axe X amène Y sur Z, l'axe Y amène Z sur X,
    /// l'axe Z amène X sur Y.
    static func turn(_ v: SIMD3<Int>, axis: Int, way: Int) -> SIMD3<Int> {
        let s = way >= 0 ? 1 : -1
        switch axis {
        case 0: return SIMD3<Int>(v.x, -s * v.z, s * v.y)
        case 1: return SIMD3<Int>(s * v.z, v.y, -s * v.x)
        default: return SIMD3<Int>(-s * v.y, s * v.x, v.z)
        }
    }

    static func dot(_ a: SIMD3<Int>, _ b: SIMD3<Int>) -> Int { a.x * b.x + a.y * b.y + a.z * b.z }

    static func cross(_ a: SIMD3<Int>, _ b: SIMD3<Int>) -> SIMD3<Int> {
        SIMD3<Int>(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }

    /// Le numéro (de 0 à 5) de la couleur d'une face d'origine : deux par axe, la face du côté positif d'abord.
    static func face(axis: Int, sign: Int) -> Int { axis * 2 + (sign > 0 ? 0 : 1) }

    mutating func apply(_ move: TwistMove) {
        guard (0...2).contains(move.axis), move.way != 0 else { return }
        for i in cubies.indices where move.layer == nil || cubies[i].at[move.axis] == move.layer {
            cubies[i].at = TwistState.turn(cubies[i].at, axis: move.axis, way: move.way)
            cubies[i].x = TwistState.turn(cubies[i].x, axis: move.axis, way: move.way)
            cubies[i].y = TwistState.turn(cubies[i].y, axis: move.axis, way: move.way)
            cubies[i].z = TwistState.turn(cubies[i].z, axis: move.axis, way: move.way)
        }
    }

    /// La couleur que cette pièce montre dans la direction `toward` ; rien si elle n'a pas de pastille de ce côté.
    static func colour(of cubie: TwistCubie, toward: SIMD3<Int>) -> Int? {
        let axes = [cubie.x, cubie.y, cubie.z]
        for k in 0..<3 {
            let side = dot(axes[k], toward)
            if side != 0 { return cubie.home[k] == side ? face(axis: k, sign: side) : nil }
        }
        return nil
    }

    /// Les neuf pastilles de la face tournée vers `front`, ligne par ligne depuis le haut, de gauche à droite pour qui
    /// la regarde avec `up` en haut. -1 là où il n'y a rien (cela n'arrive pas sur un cube entier).
    func face(front: SIMD3<Int>, up: SIMD3<Int>) -> [Int] {
        let right = TwistState.cross(up, front)
        var out: [Int] = []
        for row in [1, 0, -1] {
            for column in [-1, 0, 1] {
                let place = SIMD3<Int>(front.x + up.x * row + right.x * column, front.y + up.y * row + right.y * column,
                                       front.z + up.z * row + right.z * column)
                let found = cubies.first { $0.at == place }
                out.append(found.flatMap { TwistState.colour(of: $0, toward: front) } ?? -1)
            }
        }
        return out
    }

    /// Chaque face n'a qu'une couleur. Le cube peut être tourné tout entier : il est en ordre quand même.
    var isSolved: Bool {
        for axis in 0..<3 {
            for sign in [1, -1] {
                var toward = SIMD3<Int>(0, 0, 0)
                toward[axis] = sign
                var first: Int?
                for cubie in cubies where cubie.at[axis] == sign {
                    guard let colour = TwistState.colour(of: cubie, toward: toward) else { return false }
                    if let known = first, known != colour { return false }
                    first = colour
                }
            }
        }
        return true
    }
}

/// Où en est le cube, partagé entre le pavé (qui le tourne) et la scène (qui le montre).
final class TwistTable {
    /// Un tour à jouer : vite ou non, et s'il est retenu pour pouvoir être défait.
    struct Step: Equatable {
        var move: TwistMove
        var quick: Bool
        var kept: Bool
    }

    /// Ce que la scène doit montrer à un instant donné.
    struct Frame: Equatable {
        /// Le cube avant le tour en cours.
        var state: TwistState
        /// Le tour en cours, et où il en est, de 0 à 1.
        var moving: TwistMove?
        var progress: Float
        /// De 0 (monté) à 1 (pièces écartées).
        var apart: Float
    }

    /// Ce que le pavé doit montrer.
    struct Status: Equatable {
        /// En ordre, et rien ne tourne.
        var solved: Bool
        /// Un mélange ou une remise en ordre est en cours.
        var busy: Bool
        /// Les tours de tranche faits à la main depuis le dernier mélange.
        var turns: Int
        var apart: Bool
        /// Il y a des tours à défaire.
        var canUndo: Bool
        /// Les neuf couleurs de la face de devant.
        var face: [Int]
    }

    /// La durée d'un tour fait à la main, et celle d'un tour de mélange.
    static let slow: TimeInterval = 0.24
    static let fast: TimeInterval = 0.07
    /// Combien de tours fait un mélange.
    static let mix = 22

    private let lock = NSLock()
    private var state = TwistState()
    private var queue: [Step] = []
    private var current: Step?
    private var startedAt: TimeInterval = 0
    private var history: [TwistMove] = []
    private var turns = 0
    private var apartOn = false
    private var apartAt: TimeInterval = -1000
    private var pinnedTurn: Float?
    private var pinnedApart: Float?
    private var dice: Dice

    init(seed: UInt64 = UInt64(Date().timeIntervalSince1970 * 1000)) {
        dice = Dice(seed: seed)
        #if DEBUG
        // Pour les captures : « -twist 9 » mélange d'avance de neuf tours (toujours les mêmes), « -turn 0.5 » fige
        // la tranche du haut à mi-course, « -apart 1 » montre le cube démonté.
        if let count = UserDefaults.standard.string(forKey: "twist").flatMap({ Int($0) }), count > 0 {
            var fixed = Dice(seed: 0x54574953)
            for move in Twist.scramble(count: min(60, count), dice: &fixed) {
                state.apply(move)
                Twist.record(move, into: &history)
            }
        }
        if let at = UserDefaults.standard.string(forKey: "turn").flatMap({ Float($0) }) {
            pin(turn: at)
        }
        if let at = UserDefaults.standard.string(forKey: "apart").flatMap({ Float($0) }) {
            pinnedApart = max(0, min(1, at))
        }
        #endif
    }

    /// Fige la tranche du haut à cette part de sa course (pour les captures et les essais).
    func pin(turn: Float) {
        lock.lock()
        pinnedTurn = max(0, min(1, turn.isFinite ? turn : 0))
        current = Step(move: TwistMove(axis: 1, layer: 1, way: -1), quick: false, kept: false)
        lock.unlock()
    }

    // Tout ce qui suit est appelé verrou pris.

    private func finish(_ step: Step) {
        state.apply(step.move)
        if step.kept { Twist.record(step.move, into: &history) }
        // En ordre : il n'y a plus rien à défaire.
        if state.isSolved { history.removeAll() }
    }

    /// Termine les tours dont le temps est passé et lance les suivants.
    private func advance(_ now: TimeInterval) {
        guard pinnedTurn == nil else { return }
        while let step = current {
            let length = step.quick ? TwistTable.fast : TwistTable.slow
            guard now - startedAt >= length else { return }
            finish(step)
            // Le suivant part là où celui-ci finit. Si la scène est restée longtemps sans être dessinée, les tours
            // dont le temps est passé sont faits d'un coup : le cube est là où il devrait être.
            startedAt += length
            current = queue.isEmpty ? nil : queue.removeFirst()
        }
    }

    private func push(_ steps: [Step], now: TimeInterval) {
        queue += steps
        if current == nil, !queue.isEmpty {
            current = queue.removeFirst()
            startedAt = now
        }
    }

    private var hurried: Bool { current?.quick == true || queue.contains { $0.quick } }

    // Ce qui suit prend le verrou.

    /// Tourne une tranche, ou le cube entier. Faux si le tour est refusé : un mélange est en cours, ou trop de
    /// tours attendent déjà.
    @discardableResult
    func turn(_ move: TwistMove, now: TimeInterval) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        advance(now)
        guard pinnedTurn == nil, !hurried, queue.count < 3, (0...2).contains(move.axis), move.way != 0 else { return false }
        if let layer = move.layer {
            guard (-1...1).contains(layer) else { return false }
            // Un cube en ordre que l'on recommence à tourner : le compte repart de zéro.
            if current == nil, state.isSolved { turns = 0 }
            turns += 1
        }
        push([Step(move: move, quick: false, kept: true)], now: now)
        return true
    }

    /// Mélange le cube. Faux si quelque chose tourne déjà.
    @discardableResult
    func scramble(now: TimeInterval) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        advance(now)
        guard pinnedTurn == nil, current == nil else { return false }
        turns = 0
        push(Twist.scramble(count: TwistTable.mix, dice: &dice).map { Step(move: $0, quick: true, kept: true) }, now: now)
        return true
    }

    /// Remet le cube en ordre, en défaisant à l'envers les tours retenus. Faux s'il n'y a rien à défaire.
    @discardableResult
    func solve(now: TimeInterval) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        advance(now)
        guard pinnedTurn == nil, current == nil, !history.isEmpty else { return false }
        let back = history.reversed().map { Step(move: $0.inverse, quick: true, kept: false) }
        history.removeAll()
        turns = 0
        push(back, now: now)
        return true
    }

    /// Écarte les pièces, ou les rassemble.
    func takeApart(_ on: Bool, now: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        guard on != apartOn else { return }
        apartOn = on
        apartAt = now
    }

    /// La scène vient d'être montrée : un cube laissé démonté est rassemblé.
    func rest() {
        lock.lock()
        apartOn = false
        apartAt = -1000
        lock.unlock()
    }

    func frame(now: TimeInterval) -> Frame {
        lock.lock()
        defer { lock.unlock() }
        advance(now)
        var progress: Float = 0
        if let step = current {
            if let pinnedTurn {
                progress = pinnedTurn
            } else {
                let part = Float((now - startedAt) / (step.quick ? TwistTable.fast : TwistTable.slow))
                progress = step.quick ? max(0, min(1, part)) : CardPack.smooth(part)
            }
        }
        let moved = CardPack.smooth(Float((now - apartAt) / 0.45))
        return Frame(state: state, moving: current?.move, progress: progress, apart: pinnedApart ?? (apartOn ? moved : 1 - moved))
    }

    func status(now: TimeInterval) -> Status {
        lock.lock()
        defer { lock.unlock() }
        advance(now)
        return Status(solved: current == nil && state.isSolved, busy: hurried, turns: turns, apart: apartOn,
                      canUndo: current == nil && !history.isEmpty,
                      face: state.face(front: SIMD3<Int>(0, 0, 1), up: SIMD3<Int>(0, 1, 0)))
    }
}

enum Twist {
    static let id = "twist"
    static let table = TwistTable()

    /// L'écart entre deux pièces et le côté d'une pièce, dans le repère de l'objet (une hauteur d'objet = 1).
    static let pitch: Float = 0.18
    static let size: Float = 0.173
    static let tile: Float = 0.128
    /// De combien les pièces s'écartent quand le cube est démonté (en écarts).
    static let spread: Float = 0.5
    /// De combien le cube est tourné vers la droite du spectateur, pour montrer trois faces à la fois.
    static let yaw: Float = -0.45

    static let white: UInt32 = 0xE4E8F2
    /// Les six couleurs, dans l'ordre de `TwistState.face` : droite, gauche, dessus, dessous, devant, derrière.
    static let colours: [UInt32] = [0xFF4FA3, 0xFFB93D, white, 0x7A5CFF, 0x29C7FF, 0x3DE89B]

    /// Retient un tour pour pouvoir le défaire. Un tour qui défait le précédent l'efface ; quatre fois le même
    /// tour ne laissent rien.
    static func record(_ move: TwistMove, into history: inout [TwistMove]) {
        if let last = history.last, last == move.inverse {
            history.removeLast()
            return
        }
        if history.count >= 3, history.suffix(3).allSatisfy({ $0 == move }) {
            history.removeLast(3)
            return
        }
        history.append(move)
    }

    /// Un mélange : des quarts de tour des six faces, jamais deux fois de suite la même.
    static func scramble(count: Int, dice: inout Dice) -> [TwistMove] {
        var out: [TwistMove] = []
        while out.count < count {
            let axis = Int(dice.next() % 3)
            let layer = dice.next() % 2 == 0 ? 1 : -1
            let way = dice.next() % 2 == 0 ? 1 : -1
            if let last = out.last, last.axis == axis, last.layer == layer { continue }
            out.append(TwistMove(axis: axis, layer: layer, way: way))
        }
        return out
    }

    /// Où est une pièce : son orientation, sa place (les pièces s'écartent de `apart`), et le tour en cours si elle
    /// est dans la tranche qui tourne.
    static func transform(of cubie: TwistCubie, moving: TwistMove?, progress: Float, apart: Float) -> simd_float4x4 {
        let gap = pitch * (1 + spread * max(0, min(1, apart)))
        func column(_ v: SIMD3<Int>) -> SIMD4<Float> { SIMD4<Float>(Float(v.x), Float(v.y), Float(v.z), 0) }
        let place = SIMD4<Float>(Float(cubie.at.x) * gap, Float(cubie.at.y) * gap, Float(cubie.at.z) * gap, 1)
        let rest = simd_float4x4(columns: (column(cubie.x), column(cubie.y), column(cubie.z), place))
        guard let moving, (0...2).contains(moving.axis), moving.layer == nil || cubie.at[moving.axis] == moving.layer else { return rest }
        var axis = SIMD3<Float>(0, 0, 0)
        axis[moving.axis] = 1
        let swing = simd_quatf(angle: Float(moving.way >= 0 ? 1 : -1) * .pi / 2 * max(0, min(1, progress)), axis: axis)
        return simd_float4x4(swing) * rest
    }

    static func exhibit() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0x58C8FF)
        // Il ne tourne pas tout seul : le pavé parle de « la face de devant », qui doit rester devant.
        e.still = true
        e.silent = true
        table.rest()

        let cube = SCNNode()
        cube.name = "twist"
        cube.simdPosition = SIMD3<Float>(0, 0.5, 0)
        cube.eulerAngles = SCNVector3(0, yaw, 0)
        e.node.addChildNode(cube)

        let shell = Mat.solid(0x0E1226, rough: 0.45)
        // Mates et à peine lumineuses : une pastille brillante renvoie la lampe et perd sa couleur.
        // Le blanc est grisé et sans lueur dans la scène (pas sur le pavé) : sous la lampe, une pastille claire sature.
        let tiles = colours.map { $0 == white ? Mat.solid(0xB4BBCA, rough: 0.8) : Mat.solid($0, rough: 0.7, glow: $0, glowPower: 0.12) }
        var nodes: [SCNNode] = []
        for cubie in TwistState().cubies {
            let node = SCNNode()
            node.name = "cubie"
            cube.addChildNode(node)
            part(SCNBox(width: CGFloat(size), height: CGFloat(size), length: CGFloat(size), chamferRadius: 0.022), shell, in: node)
            // Une pastille sur chaque face qui était dehors au départ.
            for axis in 0..<3 where cubie.home[axis] != 0 {
                let sign = cubie.home[axis]
                let holder = SCNNode()
                switch axis {
                case 0: holder.eulerAngles = SCNVector3(0, sign > 0 ? Float.pi / 2 : -Float.pi / 2, 0)
                case 1: holder.eulerAngles = SCNVector3(sign > 0 ? -Float.pi / 2 : Float.pi / 2, 0, 0)
                default: holder.eulerAngles = SCNVector3(0, sign > 0 ? 0 : Float.pi, 0)
                }
                node.addChildNode(holder)
                let plane = SCNPlane(width: CGFloat(tile), height: CGFloat(tile))
                plane.cornerRadius = 0.026
                plane.cornerSegmentCount = 6
                let sticker = part(plane, tiles[TwistState.face(axis: axis, sign: sign)], at: SIMD3<Float>(0, 0, size / 2 + 0.0012), in: holder)
                sticker.name = "tile"
                sticker.castsShadow = false
            }
            nodes.append(node)
        }

        let lamp = SCNLight()
        lamp.type = .omni
        let lampNode = SCNNode()
        lampNode.light = lamp
        lampNode.simdPosition = SIMD3<Float>(0.3, 1.0, 0.6)
        e.node.addChildNode(lampNode)

        e.animate = { [unowned e] _ in
            e.power(lamp, 12)
            let frame = table.frame(now: CACurrentMediaTime())
            for (cubie, node) in zip(frame.state.cubies, nodes) {
                node.simdTransform = Twist.transform(of: cubie, moving: frame.moving, progress: frame.progress, apart: frame.apart)
            }
        }
        return e
    }
}

// MARK: - Le pavé

/// Les commandes du cube, en bas de la moitié à plat : à gauche l'état et trois boutons, à droite la face de devant.
/// On glisse le doigt le long d'une ligne ou d'une colonne pour la tourner ; les flèches basculent le cube entier.
struct TwistPad: View {
    let touched: () -> Void

    init(touched: @escaping () -> Void) {
        self.touched = touched
    }

    static let cell: CGFloat = 34
    static let gap: CGFloat = 4
    static var side: CGFloat { cell * 3 + gap * 2 }

    /// Le tour demandé par un glissement parti de `start` (dans le pavé de côté `side`, depuis son coin en haut à
    /// gauche). Vers la droite : la ligne part à droite. Vers le haut : la colonne monte. Rien si le doigt a trop
    /// peu bougé.
    static func swipe(start: CGPoint, move: CGSize, side: CGFloat) -> TwistMove? {
        let dx = move.width, dy = move.height
        guard side > 0, start.x.isFinite, start.y.isFinite, dx.isFinite, dy.isFinite, max(abs(dx), abs(dy)) >= 12 else { return nil }
        let column = min(2, max(0, Int(start.x / (side / 3))))
        let row = min(2, max(0, Int(start.y / (side / 3))))
        if abs(dx) >= abs(dy) { return TwistMove(axis: 1, layer: 1 - row, way: dx > 0 ? 1 : -1) }
        return TwistMove(axis: 0, layer: column - 1, way: dy < 0 ? -1 : 1)
    }

    static func line(_ status: TwistTable.Status) -> String {
        if status.busy { return T("Ça tourne…", "Turning…") }
        if status.solved { return status.turns > 0 ? TF("Résolu en %@ tours", "Solved in %@ turns", String(status.turns)) : T("En ordre", "Solved") }
        return TF("%@ tours", "%@ turns", String(status.turns))
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            let status = Twist.table.status(now: CACurrentMediaTime())
            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(TwistPad.line(status))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(status.solved ? Color(hex: 0x3DE89B) : Color.white.opacity(0.9))
                        .monospacedDigit()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.black.opacity(0.55)))
                    chip("shuffle", T("Mélanger", "Scramble"), on: !status.busy) {
                        Twist.table.scramble(now: CACurrentMediaTime())
                    }
                    chip("arrow.uturn.backward", T("Remettre en ordre", "Put back in order"), on: status.canUndo) {
                        Twist.table.solve(now: CACurrentMediaTime())
                    }
                    chip(status.apart ? "cube.fill" : "square.grid.3x3", status.apart ? T("Remonter", "Reassemble") : T("Démonter", "Take apart"), on: true) {
                        Twist.table.takeApart(!status.apart, now: CACurrentMediaTime())
                    }
                }
                Spacer(minLength: 0)
                pad(status.face)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: 440)
            .onChange(of: status.solved) { _, solved in
                if solved, status.turns > 0 { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            }
        }
    }

    private func chip(_ symbol: String, _ title: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button {
            act()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            touched()
        } label: {
            Label(title, systemImage: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.92))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(Color.black.opacity(0.5)))
                .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!on)
        .opacity(on ? 1 : 0.4)
    }

    private func play(_ move: TwistMove) {
        if Twist.table.turn(move, now: CACurrentMediaTime()) { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        touched()
    }

    private func arrow(_ symbol: String, _ title: String, _ move: TwistMove, wide: Bool) -> some View {
        Button {
            play(move)
        } label: {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.8))
                .frame(width: wide ? TwistPad.side : 26, height: wide ? 26 : TwistPad.side)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func pad(_ face: [Int]) -> some View {
        VStack(spacing: 2) {
            arrow("chevron.compact.up", T("Basculer le cube vers le haut", "Roll the cube up"), TwistMove(axis: 0, layer: nil, way: -1), wide: true)
            HStack(spacing: 2) {
                arrow("chevron.compact.left", T("Tourner le cube vers la gauche", "Turn the cube left"), TwistMove(axis: 1, layer: nil, way: -1), wide: false)
                grid(face)
                arrow("chevron.compact.right", T("Tourner le cube vers la droite", "Turn the cube right"), TwistMove(axis: 1, layer: nil, way: 1), wide: false)
            }
            arrow("chevron.compact.down", T("Basculer le cube vers le bas", "Roll the cube down"), TwistMove(axis: 0, layer: nil, way: 1), wide: true)
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.black.opacity(0.5)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.25), lineWidth: 1))
    }

    private func grid(_ face: [Int]) -> some View {
        VStack(spacing: TwistPad.gap) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: TwistPad.gap) {
                    ForEach(0..<3, id: \.self) { column in
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(TwistPad.paint(face, row * 3 + column))
                            .frame(width: TwistPad.cell, height: TwistPad.cell)
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 6).onEnded { value in
            if let move = TwistPad.swipe(start: value.startLocation, move: value.translation, side: TwistPad.side) { play(move) }
        })
        .accessibilityElement()
        .accessibilityLabel(T("Face du cube : glissez le long d'une ligne ou d'une colonne pour la tourner",
                              "Cube face: swipe along a row or a column to turn it"))
    }

    private static func paint(_ face: [Int], _ at: Int) -> Color {
        guard face.indices.contains(at), Twist.colours.indices.contains(face[at]) else { return Color.white.opacity(0.1) }
        return Color(hex: Twist.colours[face[at]])
    }
}
