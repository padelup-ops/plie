import SwiftUI

/// « Pavé pour Safari » : le pavé tactile de Foldpad, livré avec Foldboard comme extension de Safari (Pad/). Duo plié à
/// moitié, la page reste en haut avec un curseur, la moitié du bas devient un pavé. Cet écran dit ce que c'est, comment
/// l'activer (iOS ne laisse aucune app activer une extension à la place de la personne) et ce que Foldboard Pro ajoute.
struct PadView: View {
    @Environment(Store.self) private var store
    @Binding var showPro: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Atelier.s3) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Trackpad for Safari")
                        .font(.system(.largeTitle, design: .serif).weight(.semibold))
                        .foregroundStyle(Atelier.ink)
                    Text("Half-fold your iPhone Duo in Safari: the page stays on the upper half with a cursor, and the lower half becomes a trackpad.")
                        .foregroundStyle(Atelier.muted)
                }

                card(Text("Turn it on")) {
                    step(1, "Open Settings, then Apps › Safari › Extensions.")
                    step(2, "Choose “Foldpad for Foldboard” and turn it on.")
                    step(3, "Under Permissions, choose Allow for All Websites.")
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        Label("Open Settings", systemImage: "gear")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .clipShape(Capsule())
                    .padding(.top, 4)
                }

                card(Text("Use it")) {
                    line("rectangle.bottomhalf.inset.filled", "On a web page, tap the round button at the bottom right, or half-fold the phone.")
                    line("hand.point.up.left", "One finger moves the cursor, a tap clicks.")
                    line("arrow.up.and.down", "Two fingers scroll, a two-finger tap is a right-click, a pinch zooms.")
                    line("slider.horizontal.3", "Speed, size and the other settings are in Safari: tap the extensions button in the address bar, then Foldpad.")
                }

                card(Text(verbatim: "Foldboard Pro")) {
                    Text("Foldboard Pro adds tabs and search in the pad, the full-width keyboard, dragging, middle click, the pointer’s size and color, and full width on the front screen.")
                        .font(.subheadline)
                        .foregroundStyle(Atelier.muted)
                    if store.isPro {
                        Label("Included in your Foldboard Pro", systemImage: "checkmark.seal.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Atelier.accent)
                    } else {
                        Button { showPro = true } label: {
                            Text("See Foldboard Pro")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.bordered)
                        .clipShape(Capsule())
                    }
                }

                VStack(alignment: .leading, spacing: Atelier.s1) {
                    Label("The trackpad works inside the page, in Safari only. Nothing leaves your iPhone.", systemImage: "lock.shield")
                    Label("You also have the Foldpad app? Its trackpad takes over and this one steps aside.", systemImage: "info.circle")
                }
                .font(.footnote)
                .foregroundStyle(Atelier.muted)
            }
            .padding(.horizontal, Atelier.s2)
            .padding(.top, Atelier.s1)
            .padding(.bottom, Atelier.s4)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Atelier.bg.ignoresSafeArea())
        .tint(Atelier.accent)
        .navigationTitle("Trackpad for Safari")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func card<C: View>(_ title: Text, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            title.font(.headline).foregroundStyle(Atelier.ink)
            content()
        }
        .padding(Atelier.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .atelierCard()
    }

    private func step(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(verbatim: "\(n)")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Atelier.accent)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Atelier.accentSoft))
            Text(text).font(.subheadline).foregroundStyle(Atelier.ink)
        }
    }

    private func line(_ icon: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon).foregroundStyle(Atelier.accent).frame(width: 24)
            Text(text).font(.subheadline).foregroundStyle(Atelier.ink)
        }
    }
}
