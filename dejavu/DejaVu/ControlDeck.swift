import SwiftUI

// MARK: - Les commandes

/// Une règle graduée pour choisir le différé, puis une rangée de touches : caméra, miroir, ralenti, pause, garder, grille.
/// `compact` : posé par-dessus l'image sur un petit écran (touches plus basses).
struct ControlDeck: View {
    let session: Session
    let compact: Bool

    private var keyHeight: CGFloat { compact ? 44 : 54 }

    var body: some View {
        VStack(spacing: compact ? 10 : 16) {
            context
            DelayRuler(session: session, compact: compact)
                .coachSpot(.ruler)
            keys
                .coachSpot(.keys)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: 720)
        .animation(.easeOut(duration: 0.2), value: session.replay.mode)
        .animation(.easeOut(duration: 0.2), value: session.wheelShowing)
    }

    // MARK: La ligne du moment : la molette, le curseur de la pause, la vitesse du ralenti

    @ViewBuilder
    private var context: some View {
        if session.wheelShowing {
            hint(T("Plie : tu remontes le temps. Déplie : tu reviens au miroir.", "Fold: back in time. Unfold: back to the mirror."))
        } else if session.replay.mode == .frozen {
            scrubber
        } else if session.replay.mode == .loop {
            ratePicker
        } else if session.showWheelHint {
            hint(T("Geste raté ? Plie le téléphone pour le revoir.", "Missed a move? Fold the phone to see it again."))
        }
    }

    private func hint(_ text: String) -> some View {
        HStack(spacing: 9) {
            Rectangle()
                .fill(Tint.signal)
                .frame(width: 3, height: 15)
            Text(text)
                .font(.system(size: compact ? 12.5 : 14, weight: .medium))
                .foregroundStyle(Tint.text)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .shadow(color: Color.black.opacity(0.6), radius: 3, y: 1)
        .transition(.opacity)
    }

    // MARK: Touches

    private var keys: some View {
        let pro = session.shop.isPro
        let mode = session.replay.mode
        return HStack(spacing: 6) {
            DeckKey(label: T("CAMÉRA", "CAMERA"), height: keyHeight) {
                session.cycleLens()
            }
            DeckKey(label: T("MIROIR", "MIRROR"), active: session.mirrored, height: keyHeight) {
                session.toggleMirror()
            }
            DeckKey(label: T("RALENTI", "SLOW-MO"), active: mode == .loop, locked: !pro, height: keyHeight) {
                session.toggleLoop()
            }
            DeckKey(label: mode == .frozen ? T("REPRENDRE", "RESUME") : "PAUSE",
                    active: mode == .frozen, locked: !pro && mode != .frozen, height: keyHeight) {
                session.toggleFreeze()
            }
            DeckKey(label: T("GARDER", "KEEP"), locked: !pro, busy: session.isSaving, height: keyHeight) {
                session.saveClip()
            }
            DeckKey(label: T("GRILLE", "GRID"), active: session.showGrid, height: keyHeight) {
                Haptic.tap()
                session.setGrid(!session.showGrid)
            }
        }
    }

    // MARK: Ralenti : la vitesse

    private var ratePicker: some View {
        HStack(spacing: 6) {
            ForEach(Session.rates, id: \.self) { rate in
                DeckKey(label: "×" + rateText(rate), active: session.replay.rate == rate, height: compact ? 36 : 42) {
                    session.chooseRate(rate)
                }
            }
        }
        .transition(.opacity)
    }

    // MARK: Pause : se promener dans le temps

    private var scrubber: some View {
        VStack(alignment: .leading, spacing: 4) {
            Slider(value: Binding(get: { session.replay.scrub }, set: { session.scrubTo($0) }), in: 0...1)
                .tint(Tint.signal)
            if session.hasHinge {
                Text(T("Plie doucement le téléphone pour avancer ou reculer.", "Bend the phone gently to move through time."))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Tint.dim)
            }
        }
        .transition(.opacity)
    }
}

// MARK: - La règle du différé

/// Les différés posés sur une règle, comme les crans d'un appareil : on touche un cran, le repère s'y pose.
/// Les crans de Rewind Mirror Pro sont là aussi, en plus pâle, tant que l'achat n'est pas fait.
private struct DelayRuler: View {
    let session: Session
    let compact: Bool

    private let values = Session.freeDelays + Session.proDelays

    var body: some View {
        let selected = session.replay.delay
        let pro = session.shop.isPro
        let free = Session.freeDelays.count
        VStack(spacing: 5) {
            HStack {
                Text(T("DIFFÉRÉ, EN SECONDES", "DELAY, IN SECONDS"))
                    .foregroundStyle(Tint.dim)
                Spacer(minLength: 8)
                if !pro {
                    Text(T("12 À 60 : PRO", "12 TO 60: PRO"))
                        .foregroundStyle(Tint.signal)
                }
            }
            .font(Face.label(10.5, weight: .bold))
            .tracking(1.4)
            ZStack {
                Canvas { context, size in
                    let cell = size.width / CGFloat(values.count)
                    let base: CGFloat = 12
                    // La règle elle-même : pleine sur les crans offerts, pâle sur ceux de Pro.
                    let split = pro ? size.width : cell * CGFloat(free)
                    var open = Path()
                    open.move(to: CGPoint(x: 0, y: base))
                    open.addLine(to: CGPoint(x: split, y: base))
                    context.stroke(open, with: .color(Tint.text.opacity(0.7)), lineWidth: 1)
                    if !pro {
                        var closed = Path()
                        closed.move(to: CGPoint(x: split, y: base))
                        closed.addLine(to: CGPoint(x: size.width, y: base))
                        context.stroke(closed, with: .color(Tint.text.opacity(0.25)), lineWidth: 1)
                    }
                    for (index, seconds) in values.enumerated() {
                        let x = cell * (CGFloat(index) + 0.5)
                        let locked = !pro && index >= free
                        let chosen = seconds == selected
                        let ink = chosen ? Tint.signal : Tint.text.opacity(locked ? 0.3 : 0.75)
                        // Quatre petites graduations de part et d'autre du cran.
                        for minor: CGFloat in [-0.3, -0.15, 0.15, 0.3] {
                            var small = Path()
                            small.move(to: CGPoint(x: x + cell * minor, y: base))
                            small.addLine(to: CGPoint(x: x + cell * minor, y: base + 5))
                            context.stroke(small, with: .color(Tint.text.opacity(locked ? 0.18 : 0.4)), lineWidth: 1)
                        }
                        var tick = Path()
                        tick.move(to: CGPoint(x: x, y: base))
                        tick.addLine(to: CGPoint(x: x, y: base + 12))
                        context.stroke(tick, with: .color(ink), lineWidth: chosen ? 2 : 1)
                        if chosen {
                            var head = Path()
                            head.move(to: CGPoint(x: x - 6, y: 0))
                            head.addLine(to: CGPoint(x: x + 6, y: 0))
                            head.addLine(to: CGPoint(x: x, y: base - 2))
                            head.closeSubpath()
                            context.fill(head, with: .color(Tint.signal))
                        }
                        let label = Text("\(Int(seconds))")
                            .font(Face.digits(compact ? 13 : 15, weight: chosen ? .bold : .medium))
                            .foregroundStyle(ink)
                        context.draw(label, at: CGPoint(x: x, y: base + 12 + (size.height - base - 12) / 2), anchor: .center)
                    }
                }
                HStack(spacing: 0) {
                    ForEach(values, id: \.self) { seconds in
                        Button {
                            session.chooseDelay(seconds)
                        } label: {
                            Color.clear
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(T("Différé de \(Int(seconds)) secondes", "\(Int(seconds)) second delay"))
                    }
                }
            }
            .frame(height: compact ? 44 : 50)
        }
    }
}

// MARK: - Une touche

/// Une touche d'appareil : un rectangle, un mot. Allumée quand la fonction tourne, un petit cadenas quand elle est dans Pro.
private struct DeckKey: View {
    let label: String
    var active = false
    var locked = false
    var busy = false
    let height: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(active ? Tint.text : Tint.panel.opacity(0.88))
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(active ? Tint.text : Tint.line, lineWidth: 1)
                if busy {
                    ProgressView()
                        .tint(Tint.text)
                } else {
                    Text(label)
                        .font(Face.label(12, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(active ? Tint.ink : Tint.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 3)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay(alignment: .topTrailing) {
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Tint.signal)
                        .padding(5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityLabel(label)
    }
}
