#if DEBUG && targetEnvironment(simulator)
import Observation
import SwiftUI
import UIKit

// La démonstration filmée (`-shot demo-film`) : un doigt visible se sert de la vraie appli, avec les données d'exemple.
// Il appuie sur les mêmes boutons qu'une personne (PadRegistry) et fait tourner la même rosace. Sur le simulateur
// seulement : rien de tout cela n'est dans l'appli de l'App Store.
// Un éclair rose marque le début (le montage s'y cale) ; l'heure de chaque geste est écrite dans Documents/demo.txt.

@Observable
final class DemoHand {
    static let shared = DemoHand()
    var point = CGPoint(x: 260, y: 900)
    var down = false
    var flash = false
    /// Change à chaque appui : une onde part du doigt.
    var beat = 0
}

private struct DemoHandView: View {
    private let hand = DemoHand.shared
    @State private var wave = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            if hand.flash { Color(red: 1, green: 0, blue: 1) }
            ZStack {
                Circle().stroke(Color.black.opacity(wave ? 0 : 0.35), lineWidth: 2).scaleEffect(wave ? 1.9 : 0.8)
                Circle().fill(Color.black.opacity(hand.down ? 0.34 : 0.2))
                Circle().strokeBorder(Color.white.opacity(0.95), lineWidth: 2.5)
            }
            .frame(width: 44, height: 44)
            .shadow(color: .black.opacity(0.28), radius: 7, y: 3)
            .scaleEffect(hand.down ? 0.8 : 1)
            .animation(.easeOut(duration: 0.13), value: hand.down)
            .position(hand.point)
        }
        .ignoresSafeArea()
        .onChange(of: hand.beat) { _, _ in
            wave = false
            withAnimation(.easeOut(duration: 0.5)) { wave = true }
        }
    }
}

/// Cette fenêtre est au-dessus de l'appli : sans cela, iOS y remettrait son heure et son wifi, que Rosace masque.
private final class DemoHost: UIHostingController<DemoHandView> {
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
}

@MainActor
enum Demo {
    private static var window: UIWindow?
    private static var zero = Date()
    private static var log: [String] = []
    private static var hand: DemoHand { DemoHand.shared }
    private static var ui: UI { Launch.ui }

    static func start() {
        Task { @MainActor in
            await wait(1.6)
            ui.screen = Launch.lastInfo.wide ? .home : .calendar
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
            let top = UIWindow(windowScene: scene)
            top.windowLevel = .alert + 1
            top.isUserInteractionEnabled = false
            let host = DemoHost(rootView: DemoHandView())
            host.view.backgroundColor = .clear
            top.rootViewController = host
            top.isHidden = false
            window = top
            let size = Launch.lastInfo.size
            hand.point = CGPoint(x: size.width * 0.6, y: size.height + 80)
            await wait(0.9)
            hand.flash = true
            await wait(0.25)
            hand.flash = false
            zero = Date()
            note("debut")
            await wait(0.5)
            if Launch.lastInfo.wide { await open() } else { await closed() }
            await go(to: CGPoint(x: size.width * 0.6, y: size.height + 80), 0.6)
            note("fin")
        }
    }

    // MARK: Fermé

    private static func closed() async {
        let size = Launch.lastInfo.size
        let fab = Launch.lastInfo.fabCenter(left: false)

        // 1. Glisser depuis le bouton rond, passer sur les secteurs, relâcher sur « Liste ».
        await go(to: fab, 0.7)
        await slide(from: fab, through: [.byTag, .week, .list], named: "roue")
        await wait(1.3)

        // 2. Le billet, d'un toucher depuis la liste.
        await tap(CGPoint(x: 418, y: 368), 0.6, "billet")
        await wait(1.7)
        await tap(CGPoint(x: 376, y: 48), 0.6, "billet-ferme")
        await wait(0.5)

        // 3. Une tâche cochée.
        await tap(CGPoint(x: 35, y: 280), 0.7, "tache")
        await wait(1.3)

        // 4. Deux appuis : le pavé. Le pointeur monte jusqu'à l'onglet « Mois ».
        await go(to: fab, 0.6)
        await press("pave-roue") { ui.openWheel() }
        await wait(0.35)
        await press("pave") { ui.openPad(in: size) }
        await wait(0.6)
        let start = ui.cursor, goal = CGPoint(x: 351, y: 95)
        let from = CGPoint(x: 176, y: 568)
        let to = CGPoint(x: from.x + (goal.x - start.x) / 1.8, y: from.y + (goal.y - start.y) / 1.8)
        await go(to: from, 0.5)
        note("pointeur")
        hand.down = true
        await follow(1.1) { k in
            hand.point = mix(from, to, k)
            ui.cursor = mix(start, goal, k)
        }
        hand.down = false
        await wait(0.3)
        await press("pointeur-clic") {
            ui.cursorPulse = false
            withAnimation(.easeOut(duration: 0.35)) { ui.cursorPulse = true }
            PadRegistry.shared.hit(ui.cursor)?.tap()
        }
        await wait(0.9)
        await go(to: CGPoint(x: 341, y: 453), 0.4)
        await press("pave-ferme") { ui.closePad() }
        await wait(0.3)

        // 5. Écrire une phrase : elle devient un rendez-vous.
        await go(to: fab, 0.5)
        await slide(from: fab, through: [.newMemo, .scan, .input], named: "roue-saisie")
        await wait(0.5)
        await go(to: CGPoint(x: 200, y: 330), 0.4)
        note("ecrire")
        await type("Dentist tomorrow 3pm")
        await wait(0.9)
        // Les boutons « RDV, Tâche, Note, Boîte » : quatre zones de même taille sur une ligne.
        let frames: [CGRect] = PadRegistry.shared.areas.map { $0.frame }
        let keys: [CGRect] = frames.filter { (frame: CGRect) -> Bool in
            let tall: CGFloat = frame.height, wide: CGFloat = frame.width
            return tall > 37 && tall < 39 && wide > 70 && wide < 130
        }
        if let first = keys.min(by: { $0.minX < $1.minX }) {
            await tap(CGPoint(x: first.midX, y: first.midY), 0.5, "ajoute")
        } else {
            note("ÉCHEC boutons d'ajout introuvables")
        }
        await wait(1.5)
    }

    // MARK: Ouvert

    private static func open() async {
        await tap(CGPoint(x: 200, y: 536), 0.7, "aquarium")
        await wait(1.5)
        await tap(CGPoint(x: 210, y: 606), 0.5, "courses")
        await wait(1.2)
        await tap(CGPoint(x: 909, y: 166), 0.7, "calendrier")
        await wait(0.9)
        await tap(CGPoint(x: 121, y: 540), 0.7, "jour")
        await wait(1.5)
        await tap(CGPoint(x: 448, y: 42), 0.7, "mois-suivant")
        await wait(1.3)
    }

    // MARK: Le doigt

    private static func wait(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    private static func note(_ what: String) {
        log.append(String(format: "%.2f ", Date().timeIntervalSince(zero)) + what)
        try? log.joined(separator: "\n").write(to: Store.documents.appendingPathComponent("demo.txt"), atomically: true, encoding: .utf8)
    }

    private static func mix(_ a: CGPoint, _ b: CGPoint, _ k: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)
    }

    private static func go(to point: CGPoint, _ seconds: Double) async {
        withAnimation(.timingCurve(0.45, 0, 0.2, 1, duration: seconds)) { hand.point = point }
        await wait(seconds + 0.04)
    }

    private static func press(_ name: String, _ action: () -> Void) async {
        hand.down = true
        hand.beat += 1
        await wait(0.13)
        note(name)
        action()
        hand.down = false
        await wait(0.1)
    }

    private static func tap(_ point: CGPoint, _ seconds: Double, _ name: String) async {
        await go(to: point, seconds)
        await press(name) {
            if let target = PadRegistry.shared.hit(point) { target.tap() } else { note("ÉCHEC rien sous le doigt : " + name) }
        }
    }

    /// Suit une valeur de 0 à 1 à la cadence de l'écran : le temps commande, même si une image saute.
    private static func follow(_ seconds: Double, _ step: (CGFloat) -> Void) async {
        let begin = Date()
        while true {
            let x = min(1, Date().timeIntervalSince(begin) / seconds)
            step(CGFloat(x * x * (3 - 2 * x)))
            if x >= 1 { return }
            try? await Task.sleep(nanoseconds: 8_000_000)
        }
    }

    /// Le geste glissé de la rosace : du bouton rond jusqu'au dernier secteur, sans lever le doigt.
    private static func slide(from fab: CGPoint, through stops: [WheelAction], named name: String) async {
        let info = Launch.lastInfo
        let outer = WheelMenu.outer(screen: ui.screen, mode: ui.calMode)
        let geo = WheelGeometry.place(in: info.size, bottomInset: info.bottom, mirrored: false, outerCount: outer.count)
        var path: [CGPoint] = [fab]
        for stop in stops {
            if let i = WheelMenu.inner.firstIndex(where: { $0.action == stop }) { path.append(geo.innerLabel(i)) }
            else if let j = outer.firstIndex(where: { $0.action == stop }) { path.append(geo.outerLabel(j)) }
            else { note("ÉCHEC secteur introuvable : \(stop.rawValue)") }
        }
        hand.down = true
        hand.beat += 1
        await wait(0.16)
        note(name)
        ui.openWheel()
        await wait(0.3)
        for k in 1..<path.count {
            let a = path[k - 1], b = path[k]
            await follow(k == 1 ? 0.62 : 0.42) { x in
                let p = mix(a, b, x)
                hand.point = p
                ui.wheelDrag = p
            }
            await wait(k == path.count - 1 ? 0.34 : 0.1)
        }
        note(name + "-lache")
        hand.down = false
        ui.wheelDrag = nil
        if let last = stops.last { ui.perform(last) }
    }

    /// Écrit dans le champ de la page, lettre par lettre.
    private static func type(_ text: String) async {
        func find(_ view: UIView) -> (any UITextInput & UIView)? {
            if let field = view as? UITextView, field.isEditable { return field }
            if let field = view as? UITextField { return field }
            for sub in view.subviews { if let found = find(sub) { return found } }
            return nil
        }
        guard let page = PadScroll.window, let field = find(page) else { note("ÉCHEC champ introuvable"); return }
        for letter in text {
            field.insertText(String(letter))
            await wait(letter == " " ? 0.09 : 0.065)
        }
    }
}
#endif
