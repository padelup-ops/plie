import SwiftUI
import UIKit

/// Le haut de l'accueil : la route, la voiture et un grand panneau bleu. Il fait nuit quand l'iPhone est en mode sombre.
struct HeroView: View {
    let title: String
    let detail: String
    /// Les marges de l'écran, pour que le décor aille jusqu'aux bords.
    var gap = EdgeInsets()
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var began = Date()
    @State private var honked = Date.distantPast
    @State private var asleep = false

    private let pull: CGFloat = 260

    var body: some View {
        let big = type.isAccessibilitySize
        VStack(spacing: 0) {
            sign.padding(.leading, big ? 0 : 150)
            HStack {
                Spacer()
                ForEach(0..<2, id: \.self) { _ in Rectangle().fill(Color(UIColor(hex: 0x8A96A2))).frame(width: 6, height: 44); Spacer() }
            }
            .padding(.leading, big ? 0 : 150)
            Color.clear.frame(height: 40)
        }
        .frame(minHeight: 214, alignment: .bottom)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) {
            GeometryReader { g in
                let wide = g.size.width + gap.leading + gap.trailing + 32, high = g.size.height + gap.top + pull
                Painted(paused: calm || asleep || Launch.screen != nil) { b, size, date in road(size, date).draw(&b) }
                    .frame(width: wide, height: high)
                    .offset(x: -gap.leading - 16, y: -gap.top - pull)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: honk)
        .task { await rest() }
    }

    private var sign: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.sign(.title2)).fixedSize(horizontal: false, vertical: true)
            Text(detail).font(.footnote.weight(.semibold)).opacity(0.92).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(Color(UIColor(hex: 0x1B4F9C)), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(.white, lineWidth: 2).padding(4))
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }

    private func road(_ size: CGSize, _ date: Date) -> Road {
        var r = Road()
        r.width = size.width
        r.height = size.height
        r.scale = 0.72
        r.scenes = false
        r.focus = Double(gap.leading)...(Double(gap.leading) + 302)
        r.ground = size.height - 40
        r.top = max(Double(pull + gap.top) - 10, size.height - 250)
        r.skyTop = Double(pull)
        let hour = Calendar.current.component(.hour, from: date)
        r.camera = scheme == .dark ? 3 : Launch.screen != nil || (9..<19).contains(hour) ? 1 : 0
        r.clock = calm || Launch.screen != nil ? 5 : date.timeIntervalSince(began)
        let jump = date.timeIntervalSince(honked)
        r.hop = jump > 0 && jump < 1.2 ? 26 * abs(sin(jump * 7)) * exp(-3.4 * jump) : 0
        return r
    }

    /// Un petit bond quand on touche la voiture.
    private func honk() {
        guard !calm else { return }
        honked = Date()
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        Task { await rest() }
    }

    /// Le décor bouge, puis se repose : il n'use pas la batterie.
    private func rest() async {
        asleep = false
        let mine = honked
        try? await Task.sleep(for: .seconds(14))
        if mine == honked, !Task.isCancelled { asleep = true }
    }
}

/// Le panneau du verdict tombe et se plante, la première fois.
struct StampedSign: View {
    let verdict: Verdict
    var size: CGFloat = 84
    let first: Bool
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var landed = false

    var body: some View {
        let down = landed || !first || calm
        RoadSign(verdict: verdict, size: size)
            .rotationEffect(.degrees(down ? 0 : -16))
            .scaleEffect(down ? 1 : 2.3)
            .opacity(down ? 1 : 0)
            .animation(.interpolatingSpring(stiffness: 330, damping: 15), value: landed)
            .sensoryFeedback(trigger: landed) { _, _ in
                guard first, !calm else { return nil }
                let felt: SensoryFeedback = verdict == .stop ? .impact(weight: .heavy) : verdict == .fine ? .success : .impact(weight: .medium)
                return felt
            }
            .task {
                guard !landed else { return }
                try? await Task.sleep(for: .seconds(0.3))
                landed = true
            }
    }
}

/// Pendant la lecture, la voiture roule.
struct ReadingOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var began = Date()

    var body: some View {
        ZStack {
            Color.black.opacity(0.4).ignoresSafeArea()
            VStack(spacing: 0) {
                Painted(paused: calm) { b, size, date in
                    let t = date.timeIntervalSince(began) + 3
                    var r = Road(width: size.width, height: size.height, focus: 0...Double(size.width + 90), ground: size.height - 30, top: 14)
                    r.scale = 0.62
                    r.scenes = false
                    // La route défile sous la voiture ; l'heure du jour, elle, ne change pas.
                    r.travel = calm ? 0 : t * 190
                    r.camera = 1
                    r.clock = t
                    r.draw(&b)
                }
                .frame(height: 170)
                Text(tr("Lecture de l'annonce…")).font(.headline).foregroundStyle(Theme.ink).padding(.vertical, 18)
            }
            .frame(width: 280)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .shadow(color: .black.opacity(0.25), radius: 30)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(tr("Lecture de l'annonce"))
    }
}
