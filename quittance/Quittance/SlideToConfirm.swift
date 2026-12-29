import SwiftUI

/// Glisser pour confirmer : un geste volontaire, puisqu'il établit un document. Un simple appui montre quoi faire.
/// Avec VoiceOver, le contrôle vocal ou un clavier, c'est un bouton ordinaire.
struct SlideToConfirm: View {
    let title: String
    let action: () -> Void

    @State private var offset: CGFloat = 0
    @State private var done = false
    @ScaledMetric(relativeTo: .headline) private var scaledHeight: CGFloat = 64
    private var height: CGFloat { min(scaledHeight, 92) }
    private let inset: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            let knob = height - 2 * inset
            let travel = max(proxy.size.width - knob - 2 * inset, 1)
            let progress = offset / travel
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                Capsule().fill(Theme.enamel).frame(width: offset + knob + 2 * inset)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.accent)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(.center)
                    .padding(.leading, knob + 3 * inset)
                    .padding(.trailing, 16)
                    .frame(maxWidth: .infinity)
                    .opacity(1 - progress * 1.6)
                ZStack {
                    Image(systemName: "chevron.right.2").opacity(progress > 0.85 ? 0 : 1)
                    Image(systemName: "checkmark").opacity(progress > 0.85 ? 1 : 0)
                }
                .font(.system(size: knob * 0.38, weight: .bold))
                .foregroundStyle(Theme.enamel)
                .frame(width: knob, height: knob)
                .background(.white, in: .circle)
                .offset(x: inset + offset)
            }
            .contentShape(.capsule)
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { if !done { offset = min(max($0.translation.width, 0), travel) } }
                    .onEnded { value in
                        guard !done else { return }
                        // Un lancer rapide compte aussi, s'il va clairement au bout.
                        if offset > travel * 0.8 || (offset > travel * 0.4 && value.predictedEndTranslation.width > travel) {
                            confirm(travel)
                        } else {
                            withAnimation(.spring(duration: 0.35, bounce: 0.25)) { offset = 0 }
                        }
                    }
            )
            .simultaneousGesture(TapGesture().onEnded { hint() })
            #if DEBUG
            .task {
                guard Shot.requested == .demo else { return }
                try? await Task.sleep(for: .seconds(1 * Motion.pace))
                withAnimation(.easeInOut(duration: 0.7 * Motion.pace)) { offset = travel }
                try? await Task.sleep(for: .seconds(0.7 * Motion.pace))
                confirm(travel)
            }
            #endif
        }
        .frame(height: height)
        .sensoryFeedback(.success, trigger: done) { _, now in now }
        .accessibilityRepresentation { Button(title, action: action) }
    }

    private func confirm(_ travel: CGFloat) {
        done = true
        withAnimation(.easeOut(duration: 0.15)) { offset = travel }
        Task {
            try? await Task.sleep(for: .seconds(0.25))
            action()
            // S'il est encore là (le document n'a pas pu être établi), il redevient utilisable.
            try? await Task.sleep(for: .seconds(0.6))
            withAnimation { offset = 0 }
            done = false
        }
    }

    private func hint() {
        guard !done, offset == 0 else { return }
        withAnimation(.easeOut(duration: 0.18)) { offset = 44 }
        withAnimation(.spring(duration: 0.4, bounce: 0.4).delay(0.18)) { offset = 0 }
    }
}
