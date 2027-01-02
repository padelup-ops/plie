import SwiftUI
import UIKit

// Le pavé virtuel : un petit pavé tactile en bas de l'écran, qui déplace un pointeur. On atteint ainsi le haut
// de l'écran avec le pouce. iOS ne laisse pas une appli fabriquer de vrais touchers : chaque bouton de Rosace
// (Tap) déclare donc sa place à un registre, et le pavé déclenche celui qui est sous le pointeur.

/// Le cadre visible d'une liste qui défile : un bouton sorti de ce cadre ne compte pas.
final class ClipBox {
    var rect = CGRect.infinite
}

final class PadRegistry {
    static let shared = PadRegistry()

    struct Target {
        var frame = CGRect.null
        var layer = 0
        var clip: ClipBox?
        var shown = true
        var tap: () -> Void
        var hold: (() -> Void)?
    }

    private var targets: [UUID: Target] = [:]

    func place(_ id: UUID, frame: CGRect, layer: Int, clip: ClipBox?, tap: @escaping () -> Void, hold: (() -> Void)?) {
        targets[id] = Target(frame: frame, layer: layer, clip: clip, shown: true, tap: tap, hold: hold)
        if targets.count > 900 { targets = targets.filter { $0.value.shown } }
    }

    /// Le bouton a été redessiné : ses actions peuvent avoir changé.
    func refresh(_ id: UUID, layer: Int, clip: ClipBox?, tap: @escaping () -> Void, hold: (() -> Void)?) {
        guard var target = targets[id] else { return }
        target.layer = layer
        target.clip = clip
        target.tap = tap
        target.hold = hold
        targets[id] = target
    }

    func show(_ id: UUID, _ shown: Bool) { targets[id]?.shown = shown }

    /// Les zones touchables affichées, coupées au cadre de leur liste : pour les captures (la démo du site s'en sert).
    var areas: [(frame: CGRect, layer: Int)] {
        targets.values.filter(\.shown).compactMap { target in
            let frame = target.clip.map { target.frame.intersection($0.rect) } ?? target.frame
            return frame.isNull || frame.isEmpty || frame.isInfinite ? nil : (frame, target.layer)
        }
    }

    /// Le bouton sous le point : celui de l'étage le plus haut, et à étage égal le plus petit.
    func hit(_ point: CGPoint) -> Target? {
        var best: Target?
        var bestArea = CGFloat.infinity
        for target in targets.values where target.shown {
            var frame = target.frame
            if let clip = target.clip { frame = frame.intersection(clip.rect) }
            guard !frame.isNull, frame.contains(point) else { continue }
            let area = frame.width * frame.height
            if let current = best {
                if target.layer < current.layer { continue }
                if target.layer == current.layer && area >= bestArea { continue }
            }
            best = target
            bestArea = area
        }
        return best
    }
}

private struct PadTarget: ViewModifier {
    @Environment(\.padLayer) private var layer
    @Environment(\.padClip) private var clip
    @State private var id = UUID()
    let tap: () -> Void
    let hold: (() -> Void)?

    func body(content: Content) -> some View {
        let _ = PadRegistry.shared.refresh(id, layer: layer, clip: clip, tap: tap, hold: hold)
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                PadRegistry.shared.place(id, frame: frame, layer: layer, clip: clip, tap: tap, hold: hold)
            }
            .onAppear { PadRegistry.shared.show(id, true) }
            .onDisappear { PadRegistry.shared.show(id, false) }
    }
}

extension View {
    /// Rend cette vue touchable par le pointeur du pavé virtuel.
    func padTarget(tap: @escaping () -> Void, hold: (() -> Void)? = nil) -> some View {
        modifier(PadTarget(tap: tap, hold: hold))
    }
}

// MARK: - Faire défiler ce qui est sous le pointeur

enum PadScroll {
    static var window: UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        return windows.first { $0.isKeyWindow } ?? windows.first
    }

    /// La liste qui défile sous le point (la plus en avant).
    static func scrollView(at point: CGPoint) -> UIScrollView? {
        guard let window = PadScroll.window else { return nil }
        var found: UIScrollView?
        func walk(_ view: UIView) {
            if view.isHidden || view.alpha < 0.01 { return }
            if let scroll = view as? UIScrollView, scroll.isScrollEnabled,
               scroll.contentSize.height > scroll.bounds.height + 2,
               scroll.convert(scroll.bounds, to: window).contains(point) {
                found = scroll
            }
            for sub in view.subviews { walk(sub) }
        }
        walk(window)
        return found
    }

    static func scroll(at point: CGPoint, by dy: CGFloat, animated: Bool) {
        guard let view = scrollView(at: point) else { return }
        let low = -view.adjustedContentInset.top
        let high = max(low, view.contentSize.height - view.bounds.height + view.adjustedContentInset.bottom)
        let y = min(high, max(low, view.contentOffset.y + dy))
        view.setContentOffset(CGPoint(x: view.contentOffset.x, y: y), animated: animated)
    }

    static func page(at point: CGPoint, down: Bool) {
        guard let view = scrollView(at: point) else { return }
        scroll(at: point, by: view.bounds.height * 0.7 * (down ? 1 : -1), animated: true)
    }

    static func top(at point: CGPoint) {
        guard let view = scrollView(at: point) else { return }
        view.setContentOffset(CGPoint(x: view.contentOffset.x, y: -view.adjustedContentInset.top), animated: true)
    }
}

// MARK: - Le pointeur

struct CursorShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let pts: [(CGFloat, CGFloat)] = [(0, 0), (0, 20.5), (5.2, 15.8), (8.8, 24), (12, 22.6), (8.4, 14.6), (15, 14.6)]
        p.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
        for pt in pts.dropFirst() { p.addLine(to: CGPoint(x: pt.0, y: pt.1)) }
        p.closeSubpath()
        return p
    }
}

struct CursorView: View {
    @Environment(UI.self) private var ui

    var body: some View {
        ZStack(alignment: .topLeading) {
            Circle()
                .stroke(Theme.accent.opacity(0.7), lineWidth: 2)
                .frame(width: 34, height: 34)
                .scaleEffect(ui.cursorPulse ? 1 : 0.2)
                .opacity(ui.cursorPulse ? 0 : 0.9)
                .offset(x: -17, y: -17)
            CursorShape()
                .fill(Color.black)
                .overlay(CursorShape().stroke(Color.white, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round)))
                .frame(width: 16, height: 25)
                .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                .scaleEffect(ui.cursorDown ? 0.86 : 1, anchor: .topLeading)
        }
        .frame(width: 16, height: 25, alignment: .topLeading)
        .offset(x: ui.cursor.x, y: ui.cursor.y)
        .allowsHitTesting(false)
    }
}

// MARK: - Le pavé

struct PadPanel: View {
    @Environment(UI.self) private var ui
    @Environment(\.screen) private var screen

    /// Où était le pointeur (ou le pavé) au début du geste en cours.
    @State private var origin: CGPoint?
    @State private var moved = false
    @State private var heldFired = false
    @State private var holdWork: DispatchWorkItem?
    /// Quand le doigt s'est posé.
    @State private var began: Date?
    @State private var lastScroll: CGFloat = 0
    @State private var dragStart: CGSize?
    @State private var sizeStart: CGFloat?
    @GestureState private var touching = false

    private var unit: CGFloat { ui.padSize }

    var body: some View {
        let width = min(260 * unit, screen.size.width - 16)
        VStack(spacing: 8) {
            // La croix est posée à côté de la poignée, pas dedans : fermer ne dépend pas du geste qui déplace le pavé.
            ZStack(alignment: screen.lefty ? .leading : .trailing) {
                Capsule().fill(Theme.ink3).frame(width: 36, height: 5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(moveGesture)
                Button { ui.closePad() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Theme.ink3))
                        .contentShape(Rectangle().inset(by: -9))
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(L("Fermer le pavé"))
            }
            .frame(height: 26)

            HStack(spacing: 8) {
                // La bande qui fait défiler est au bord, du côté du pouce.
                if screen.lefty { scrollStrip }
                touchArea
                if !screen.lefty { scrollStrip }
            }
            .frame(height: 128 * unit)

            HStack(spacing: 8) {
                key("arrow.up.to.line", L("Remonter tout en haut")) { PadScroll.top(at: ui.cursor) }
                key("chevron.up", L("Monter")) { PadScroll.page(at: ui.cursor, down: false) }
                key("chevron.down", L("Descendre")) { PadScroll.page(at: ui.cursor, down: true) }
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink2)
                    .frame(width: 34, height: 36)
                    .contentShape(Rectangle())
                    .gesture(resizeGesture)
                    .accessibilityLabel(L("Changer la taille du pavé"))
            }
        }
        .padding(10)
        .frame(width: width)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Theme.card)
                .shadow(color: .black.opacity(0.22), radius: 18, y: 6)
        )
        .offset(clamped(ui.padOffset, width: width))
        .padding(.bottom, max(screen.bottom - 12, 6))
    }

    private var touchArea: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Theme.seg)
            .overlay(
                VStack(spacing: 3) {
                    Text(L("Glissez pour déplacer le pointeur"))
                    Text(L("Touchez pour cliquer, restez appuyé pour un appui long"))
                }
                .font(Theme.font(11))
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.ink3)
                .padding(.horizontal, 10)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .updating($touching) { _, state, _ in state = true }
                    .onChanged { value in
                        if origin == nil {
                            origin = ui.cursor
                            moved = false
                            heldFired = false
                            began = value.time
                            ui.cursorDown = true
                            let work = DispatchWorkItem { fireHold() }
                            holdWork = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55, execute: work)
                        }
                        let dx = value.translation.width, dy = value.translation.height
                        if !moved && (dx * dx + dy * dy).squareRoot() > 6 {
                            moved = true
                            holdWork?.cancel()
                            ui.cursorDown = false
                        }
                        if moved, let origin {
                            let x = origin.x + dx * 1.8, y = origin.y + dy * 1.8
                            ui.cursor = CGPoint(x: min(screen.size.width - 4, max(2, x)), y: min(screen.size.height - 4, max(2, y)))
                        }
                    }
                    .onEnded { value in
                        holdWork?.cancel()
                        // Un iPhone occupé peut lever le doigt avant que l'attente n'aboutisse : c'est la durée du geste qui compte.
                        if !moved && !heldFired {
                            if let began, value.time.timeIntervalSince(began) >= 0.55 { fireHold() } else { click() }
                        }
                        origin = nil
                        ui.cursorDown = false
                    }
            )
            .onChange(of: touching) { _, now in
                // iOS a repris le doigt : ni clic ni appui long, et le prochain geste repart d'où est le pointeur.
                guard !now else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    guard origin != nil, !touching else { return }
                    holdWork?.cancel()
                    origin = nil
                    ui.cursorDown = false
                }
            }
            .accessibilityLabel(L("Pavé tactile"))
    }

    private var scrollStrip: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Theme.seg)
            .frame(width: 40)
            .overlay(Image(systemName: "chevron.up.chevron.down").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink2))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { value in
                        // Comme une molette : glisser vers le bas fait descendre dans la liste.
                        let delta = value.translation.height - lastScroll
                        lastScroll = value.translation.height
                        PadScroll.scroll(at: ui.cursor, by: delta * 2.2, animated: false)
                    }
                    .onEnded { _ in lastScroll = 0 }
            )
            .accessibilityLabel(L("Faire défiler"))
    }

    private func key(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button { Haptic.tap(); action() } label: {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.seg))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { value in
                if dragStart == nil { dragStart = ui.padOffset }
                let start = dragStart ?? .zero
                ui.padOffset = CGSize(width: start.width + value.translation.width, height: start.height + value.translation.height)
            }
            .onEnded { _ in
                dragStart = nil
                ui.padOffset = clamped(ui.padOffset, width: min(260 * unit, screen.size.width - 16))
            }
    }

    private var resizeGesture: some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { value in
                if sizeStart == nil { sizeStart = ui.padSize }
                let grow = (value.translation.width + value.translation.height) / 260
                ui.padSize = min(1.45, max(0.8, (sizeStart ?? 1) + grow))
            }
            .onEnded { _ in sizeStart = nil }
    }

    /// Le pavé reste à l'écran : le décalage est borné.
    private func clamped(_ offset: CGSize, width: CGFloat) -> CGSize {
        let roomX = max(0, (screen.size.width - width) / 2 - 6)
        let roomUp = max(0, screen.size.height - 300 * unit)
        return CGSize(width: min(roomX, max(-roomX, offset.width)), height: min(0, max(-roomUp, offset.height)))
    }

    private func click() {
        Haptic.tap()
        Sound.padClick.play()
        pulse()
        PadRegistry.shared.hit(ui.cursor)?.tap()
    }

    private func fireHold() {
        guard origin != nil, !moved else { return }
        heldFired = true
        ui.cursorDown = false
        if let target = PadRegistry.shared.hit(ui.cursor) {
            Haptic.bump()
            Sound.padClick.play()
            pulse()
            if let hold = target.hold { hold() } else { target.tap() }
        }
    }

    private func pulse() {
        ui.cursorPulse = false
        withAnimation(.easeOut(duration: 0.35)) { ui.cursorPulse = true }
    }
}
