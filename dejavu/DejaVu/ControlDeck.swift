import SwiftUI

// MARK: - Les commandes

/// Le choix du différé, puis les boutons : caméra, miroir, ralenti, pause, garder, grille.
/// `compact` : posé par-dessus l'image sur un petit écran (boutons plus petits, sans légende).
struct ControlDeck: View {
    let session: Session
    let compact: Bool

    private var buttonSize: CGFloat { compact ? 50 : 64 }

    var body: some View {
        VStack(spacing: compact ? 12 : 18) {
            if session.wheelShowing {
                hint(T("Plie : tu remontes le temps. Déplie : tu reviens au miroir.", "Fold: back in time. Unfold: back to the mirror."),
                     symbol: "dial.high.fill")
            } else if session.replay.mode == .frozen {
                scrubber
            } else if session.replay.mode == .loop {
                ratePicker
            } else if session.showWheelHint {
                hint(T("Plie doucement le téléphone pour remonter le temps", "Gently fold the phone to go back in time"),
                     symbol: "dial.high.fill")
            }
            delayChips
            buttons
        }
        .frame(maxWidth: 720)
        .animation(.easeOut(duration: 0.2), value: session.replay.mode)
        .animation(.easeOut(duration: 0.2), value: session.wheelShowing)
    }

    // MARK: La molette : le geste, en une ligne

    private func hint(_ text: String, symbol: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(Tint.lime)
            Text(text)
                .foregroundStyle(Tint.text)
                .multilineTextAlignment(.leading)
        }
        .font(.system(compact ? .footnote : .subheadline, design: .rounded, weight: .semibold))
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Capsule().fill(Tint.ink.opacity(0.72)).overlay(Capsule().strokeBorder(Tint.line, lineWidth: 1)))
        .padding(.horizontal, 16)
        .transition(.opacity)
    }

    // MARK: Différé

    private var delayChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Session.freeDelays + Session.proDelays, id: \.self) { seconds in
                    delayChip(seconds)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func delayChip(_ seconds: Double) -> some View {
        let selected = session.replay.delay == seconds
        let locked = Session.proDelays.contains(seconds) && !session.shop.isPro
        return Button {
            session.chooseDelay(seconds)
        } label: {
            HStack(spacing: 5) {
                Text("\(Int(seconds)) s")
                    .monospacedDigit()
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .bold))
                }
            }
            .font(.system(compact ? .subheadline : .body, design: .rounded, weight: .bold))
            .foregroundStyle(selected ? Tint.ink : (locked ? Tint.dim : Tint.text))
            .padding(.horizontal, compact ? 14 : 18)
            .frame(height: compact ? 38 : 46)
            .background(
                Capsule()
                    .fill(selected ? Tint.lime : Tint.panel.opacity(0.9))
                    .overlay(Capsule().strokeBorder(selected ? Tint.lime : Tint.line, lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(T("Différé de \(Int(seconds)) secondes", "\(Int(seconds)) second delay"))
    }

    // MARK: Boutons

    private var buttons: some View {
        let pro = session.shop.isPro
        let mode = session.replay.mode
        return HStack(alignment: .top, spacing: 0) {
            DeckButton(symbol: "arrow.triangle.2.circlepath.camera", caption: T("Caméra", "Camera"),
                       size: buttonSize, showCaption: !compact) {
                session.cycleLens()
            }
            DeckButton(symbol: "arrow.left.and.right.righttriangle.left.righttriangle.right", caption: T("Miroir", "Mirror"),
                       size: buttonSize, showCaption: !compact, active: session.mirrored) {
                session.toggleMirror()
            }
            DeckButton(symbol: "repeat", caption: T("Ralenti", "Slow-mo"),
                       size: buttonSize, showCaption: !compact, active: mode == .loop, locked: !pro) {
                session.toggleLoop()
            }
            DeckButton(symbol: mode == .frozen ? "play.fill" : "pause.fill",
                       caption: mode == .frozen ? T("Reprendre", "Resume") : T("Pause", "Pause"),
                       size: buttonSize, showCaption: !compact, active: mode == .frozen, locked: !pro && mode != .frozen) {
                session.toggleFreeze()
            }
            DeckButton(symbol: "square.and.arrow.down", caption: T("Garder", "Keep"),
                       size: buttonSize, showCaption: !compact, locked: !pro, busy: session.isSaving) {
                session.saveClip()
            }
            DeckButton(symbol: "grid", caption: T("Grille", "Grid"),
                       size: buttonSize, showCaption: !compact, active: session.showGrid) {
                Haptic.tap()
                session.setGrid(!session.showGrid)
            }
        }
        .padding(.horizontal, 8)
    }

    // MARK: Ralenti : la vitesse

    private var ratePicker: some View {
        HStack(spacing: 8) {
            ForEach(Session.rates, id: \.self) { rate in
                let selected = session.replay.rate == rate
                Button {
                    session.chooseRate(rate)
                } label: {
                    Text("×" + rateText(rate))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(selected ? Tint.ink : Tint.text)
                        .frame(maxWidth: .infinity)
                        .frame(height: compact ? 38 : 46)
                        .background(
                            Capsule()
                                .fill(selected ? Tint.lime : Tint.panel.opacity(0.9))
                                .overlay(Capsule().strokeBorder(selected ? Tint.lime : Tint.line, lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .transition(.opacity)
    }

    // MARK: Pause : se promener dans le temps

    private var scrubber: some View {
        VStack(spacing: 6) {
            Slider(value: Binding(get: { session.replay.scrub }, set: { session.scrubTo($0) }), in: 0...1)
                .tint(Tint.lime)
            if session.hasHinge {
                Text(T("Plie doucement le téléphone pour avancer ou reculer", "Bend the phone gently to move through time"))
                    .font(.system(.caption, design: .rounded, weight: .medium))
                    .foregroundStyle(Tint.dim)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 20)
        .transition(.opacity)
    }
}

// MARK: - Un bouton rond

private struct DeckButton: View {
    let symbol: String
    let caption: String
    let size: CGFloat
    let showCaption: Bool
    var active = false
    var locked = false
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(active ? Tint.lime : Tint.panel.opacity(0.9))
                        .overlay(Circle().strokeBorder(active ? Tint.lime : Tint.line, lineWidth: 1))
                    if busy {
                        ProgressView()
                            .tint(Tint.text)
                    } else {
                        Image(systemName: symbol)
                            .font(.system(size: size * 0.36, weight: .semibold))
                            .foregroundStyle(active ? Tint.ink : Tint.text)
                    }
                }
                .frame(width: size, height: size)
                .overlay(alignment: .topTrailing) {
                    if locked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: size * 0.2, weight: .bold))
                            .foregroundStyle(Tint.ink)
                            .frame(width: size * 0.38, height: size * 0.38)
                            .background(Circle().fill(Tint.lime))
                            .offset(x: size * 0.08, y: -size * 0.08)
                    }
                }
                if showCaption {
                    Text(caption)
                        .font(.system(.caption, design: .rounded, weight: .semibold))
                        .foregroundStyle(Tint.dim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityLabel(caption)
    }
}
