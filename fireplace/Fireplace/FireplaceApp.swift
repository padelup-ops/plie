import SwiftUI
import AVFoundation

// MARK: - Fireplace
//
// Un feu de cheminée pour l'iPhone Duo, et pour lui seul. Posé à moitié plié sur une table, le volet debout
// devient le mur (la cheminée, le feu) et le volet couché devient le sol (l'âtre, le parquet, le tapis, le chat
// qui dort). Duo fermé, l'écran extérieur montre un petit Duo qui s'ouvre sur une table et invite à en faire
// autant (Cover.swift) ; un autre iPhone voit la même invitation, qui dit pour quel appareil l'app est faite,
// avec un aperçu du feu coupé au milieu de l'écran.
//
// Le dessin lui-même est dans Web/index.html (un seul shader). Ici : la coque, la charnière, les sons,
// les vibrations, la veille, les claquements de doigts (Ears.swift), le relief qui suit le regard (Head.swift)
// et les réglages.

@main
struct FireplaceApp: App {
    @State private var hearth = Hearth()
    @State private var shop = Shop()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Le feu se mêle à la musique qui joue déjà, et se tait avec le bouton silence.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(hearth)
                .environment(shop)
                .task {
                    hearth.plusChanged(shop.owned)
                    await shop.start()
                }
                .onChange(of: shop.owned) { _, owned in hearth.plusChanged(owned) }
                .onChange(of: shop.thanks) { _, _ in hearth.thank() }
                .preferredColorScheme(.dark)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                .onChange(of: scenePhase) { _, phase in hearth.setActive(phase == .active) }
        }
    }
}

/// Le français et l'anglais sont écrits dans le code.
enum Lang {
    static let french = (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("fr")
}

func T(_ fr: String, _ en: String) -> String { Lang.french ? fr : en }

// MARK: - L'écran

struct RootView: View {
    @Environment(Hearth.self) private var hearth

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            ZStack {
                Color.black
                FireView(hearth: hearth)

                // Le temps que le feu prenne : on part du noir.
                Color.black
                    .opacity(hearth.lit ? 0 : 1)
                    .allowsHitTesting(false)

                VStack(spacing: 14) {
                    Spacer(minLength: 0)
                    if hearth.out {
                        // Le feu est éteint : dans le noir, un mot très discret dit comment le rallumer.
                        Text(hearth.snapOn
                             ? T("Claquez des doigts ou touchez l'écran pour rallumer le feu.", "Snap your fingers or tap the screen to light the fire.")
                             : T("Touchez l'écran pour rallumer le feu.", "Tap the screen to light the fire."))
                            .font(.system(.footnote, design: .rounded).weight(.medium))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white.opacity(0.34))
                            .padding(.horizontal, 24)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                    }
                    if hearth.showHint {
                        // Les claquements de doigts ne sont rappelés que s'ils sont en route.
                        Text(hearth.hint)
                            .font(.system(.callout, design: .rounded).weight(.semibold))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white.opacity(0.92))
                            .shadow(color: .black.opacity(0.8), radius: 6, y: 1)
                            .padding(.horizontal, 24)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                    }
                    if let note = hearth.note, !hearth.cover {
                        Text(note)
                            .font(.system(.callout, design: .rounded).weight(.semibold))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white.opacity(0.92))
                            .shadow(color: .black.opacity(0.8), radius: 6, y: 1)
                            .padding(.horizontal, 24)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                    }
                    if hearth.showControls {
                        Controls()
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .padding(.bottom, max(22, insets.bottom + 10))
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Duo fermé (ou autre iPhone) : l'invitation à l'ouvrir prend toute la place.
                if hearth.cover {
                    CoverView(insets: insets)
                        .transition(.opacity)
                }

                // Fireplace+ : la carte de l'achat, devant le feu ou devant l'invitation.
                if hearth.showPlus {
                    PlusCard(insets: insets)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .onChange(of: proxy.size, initial: true) { _, size in
                hearth.screenChanged(shortSide: Double(min(size.width, size.height)))
            }
            .animation(.easeInOut(duration: 0.9), value: hearth.cover)
            .animation(.easeOut(duration: 0.9), value: hearth.lit)
            .animation(.easeInOut(duration: 0.3), value: hearth.showControls)
            .animation(.easeInOut(duration: 0.35), value: hearth.showPlus)
            .animation(.easeInOut(duration: 0.6), value: hearth.showHint)
            .animation(.easeInOut(duration: 0.5), value: hearth.note)
            // Le mot du feu éteint attend que la pièce soit dans le noir, et s'efface dès que le feu reprend.
            .animation(hearth.out ? Animation.easeInOut(duration: 1.4).delay(3.2) : Animation.easeOut(duration: 0.4), value: hearth.out)
        }
        .ignoresSafeArea()
        .background(Color.black)
        .onHinge { angle, closed in hearth.hingeChanged(angle: angle, closed: closed) }
    }
}

// MARK: - Les réglages
//
// Six boutons, qui n'apparaissent que si on touche l'écran ailleurs que sur le feu, le tapis ou l'animal,
// et qui s'effacent seuls : rien ne doit rester devant le feu.

struct Controls: View {
    @Environment(Hearth.self) private var hearth

    private var petSymbol: String {
        switch hearth.pet {
        case .cat: return "cat.fill"
        case .dog, .golden: return "dog.fill"
        case .nobody: return "pawprint.fill"
        }
    }

    private var petLabel: String {
        switch hearth.pet {
        case .cat: return T("Chat", "Cat")
        case .dog: return T("Teckel", "Dachshund")
        case .golden: return "Golden"
        case .nobody: return T("Seul", "None")
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            ControlButton(symbol: hearth.soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill",
                          label: T("Son", "Sound"), on: hearth.soundOn) { hearth.toggleSound() }
            // Qui dort sur le tapis : le chat, puis le teckel, puis le golden retriever, puis personne.
            ControlButton(symbol: petSymbol, label: petLabel, on: hearth.pet != .nobody) { hearth.cyclePet() }
            ControlButton(symbol: "moon.zzz.fill", label: hearth.timerLabel, on: hearth.timerEnd != nil) { hearth.cycleTimer() }
            // Deux claquements de doigts éteignent le feu, un seul le rallume (le micro est demandé à ce moment-là).
            ControlButton(symbol: "ear.fill", label: T("Clac", "Snap"), on: hearth.snapOn) { hearth.toggleSnap() }
            // Le relief suit le regard (la caméra est demandée à ce moment-là).
            ControlButton(symbol: "view.3d", label: "3D", on: hearth.headOn) { hearth.toggleHead() }
            ControlButton(symbol: "gift.fill", label: T("Noël", "Xmas"), on: hearth.xmasOn) { hearth.toggleXmas() }
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.10)))
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 440)
        .padding(.horizontal, 8)
        .environment(\.colorScheme, .dark)
    }
}

struct ControlButton: View {
    let symbol: String
    let label: String
    let on: Bool
    let action: () -> Void

    private static let ember = Color(red: 1.0, green: 0.55, blue: 0.22)

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 21, weight: .semibold))
                    .frame(height: 26)
                Text(label)
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(on ? Self.ember : Color.white.opacity(0.55))
            .frame(minWidth: 46, maxWidth: 72, minHeight: 62, maxHeight: 62)
            .background(Color.white.opacity(on ? 0.10 : 0.04), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
