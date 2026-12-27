import MetalKit
import SwiftUI
import UIKit

// Les écrans. L'image (caméra ou démonstration, avec les effets) remplit tout ; l'accueil est une feuille posée
// dessus, et pendant le jeu il ne reste qu'une barre de boutons, une légende et le panneau des techniques.

// MARK: - L'image

/// La vue Metal où `Dojo` dessine chaque image.
struct StageView: UIViewRepresentable {
    let dojo: Dojo

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: dojo.renderer?.device)
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 60
        view.isOpaque = true
        view.backgroundColor = UIColor(red: 10 / 255, green: 11 / 255, blue: 16 / 255, alpha: 1)
        view.isUserInteractionEnabled = false
        view.delegate = dojo
        dojo.camera.previewLayer = view.layer
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {}
}

// MARK: - La racine

struct RootView: View {
    @EnvironmentObject private var dojo: Dojo
    @State private var hinge: Double?
    @State private var outerReady = false

    var body: some View {
        GeometryReader { outer in
            let safe = outer.safeAreaInsets
            GeometryReader { geo in
                if Launch.selfTurned {
                    // Captures automatiques sur iPad et sur iPhone Duo, où le système ne couche pas l'appli à sa
                    // demande : elle se dessine elle-même tournée d'un quart de tour dans l'écran resté droit, et la
                    // capture est redressée ensuite.
                    let lying = CGSize(width: geo.size.height, height: geo.size.width)
                    screen(lying, EdgeInsets())
                        .frame(width: lying.width, height: lying.height)
                        .rotationEffect(.degrees(90))
                        .frame(width: geo.size.width, height: geo.size.height)
                } else {
                    screen(geo.size, safe)
                }
            }
            .ignoresSafeArea()
        }
        .background(Ink.ink.ignoresSafeArea())
        .onHingeAngle { hinge = Launch.hinge ?? $0 }
        .outerScreen(isEnabled: $dojo.cameraOn, onAvailabilityChange: { outerReady = $0 }) {
            OuterMirror(dojo: dojo)
        }
        .onAppear { if let forced = Launch.hinge { hinge = forced } }
    }

    /// L'iPhone Duo posé à demi ouvert, pli à l'horizontale : la moitié du haut est debout, celle du bas à plat.
    private func isHalf(_ size: CGSize) -> Bool {
        guard let degrees = hinge else { return false }
        return degrees >= 55 && degrees <= 150 && size.height > size.width * 1.15
    }

    @ViewBuilder
    private func screen(_ size: CGSize, _ safe: EdgeInsets) -> some View {
        let half = isHalf(size)
        ZStack(alignment: .top) {
            StageView(dojo: dojo)
                .frame(width: size.width, height: half ? size.height / 2 : size.height)
                .frame(maxHeight: .infinity, alignment: .top)
                .accessibilityLabel(L("Image filmée avec les effets des techniques"))
            if dojo.mode == .home {
                HomeScreen(size: size, safe: safe, half: half)
            } else {
                PlayScreen(size: size, safe: safe, half: half)
            }
            if let toast = dojo.toast {
                Text(toast)
                    .font(Ink.body(15, .bold))
                    .foregroundStyle(Ink.ink)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 10).padding(.horizontal, 16)
                    .background(Ink.paper)
                    .frame(maxWidth: min(size.width * 0.92, 480))
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, max(22, safe.bottom + 8))
                    .transition(.opacity)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .frame(width: size.width, height: size.height)
        .onAppear { dojo.half = half }
        .onChange(of: half) { _, now in dojo.half = now }
    }
}

// MARK: - L'accueil

struct HomeScreen: View {
    @EnvironmentObject private var dojo: Dojo
    let size: CGSize
    let safe: EdgeInsets
    let half: Bool

    /// La colonne de l'accueil défile. Sauf quand l'appli se dessine elle-même couchée, pour les captures : le
    /// système floute une vue défilante que l'on a tournée, alors on la pose telle quelle, coupée à l'écran.
    @ViewBuilder private func scroller<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        if Launch.selfTurned {
            content().frame(height: size.height, alignment: .top).clipped()
        } else {
            ScrollView(.vertical, showsIndicators: false) { content() }
        }
    }

    var body: some View {
        let layout = HomeLayout.make(size, half: half)
        if layout.wide {
            scroller {
                sheet(wide: true)
                    .padding(.leading, max(pad, safe.leading + 12))
                    .padding(.trailing, min(110, max(40, size.width * 0.08)))
                    .padding(.top, max(pad, safe.top + 8))
                    .padding(.bottom, max(pad, safe.bottom + 8))
                    .frame(width: layout.sheetWidth, alignment: .leading)
                    .frame(minHeight: size.height, alignment: .top)
                    .background(alignment: .leading) {
                        ZStack {
                            LinearGradient(stops: [.init(color: Ink.ink, location: 0), .init(color: Ink.ink.opacity(0.96), location: 0.66),
                                                   .init(color: Ink.ink.opacity(0), location: 1)], startPoint: .leading, endPoint: .trailing)
                            Dots().mask(LinearGradient(colors: [.black, .black, .clear], startPoint: .leading, endPoint: .trailing))
                        }
                    }
            }
            .frame(width: layout.sheetWidth)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: layout.peek)
                    sheet(wide: false)
                        .padding(.leading, max(20, safe.leading + 12))
                        .padding(.trailing, max(20, safe.trailing + 12))
                        .padding(.bottom, max(28, safe.bottom + 12))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(minHeight: size.height - layout.peek, alignment: .top)
                        .background {
                            ZStack {
                                LinearGradient(stops: [.init(color: Ink.ink.opacity(0), location: 0), .init(color: Ink.ink, location: 1)],
                                               startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 84 / max(84, size.height - layout.peek)))
                                Dots().mask(LinearGradient(colors: [.clear, .black], startPoint: .top,
                                                           endPoint: UnitPoint(x: 0.5, y: 84 / max(84, size.height - layout.peek))))
                            }
                        }
                }
            }
        }
    }

    private var pad: CGFloat { min(48, max(22, size.width * 0.04)) }

    @ViewBuilder
    private func sheet(wide: Bool) -> some View {
        let big = wide ? min(138, max(72, size.width * 0.11)) : min(104, max(64, size.width * 0.22))
        VStack(alignment: .leading, spacing: wide ? 22 : 20) {
            VStack(alignment: .leading, spacing: wide ? 20 : 14) {
                HStack(alignment: .top, spacing: 16) {
                    Title(size: big)
                    VStack(spacing: 0) {
                        Text("気").font(Ink.display(wide ? min(40, max(24, size.width * 0.032)) : 26))
                        Text("合").font(Ink.display(wide ? min(40, max(24, size.width * 0.032)) : 26))
                    }
                    .foregroundStyle(Ink.hot)
                    .padding(.top, big * 0.1)
                    .accessibilityHidden(true)
                }
                Text(L("Filme-toi, fais le geste : la technique surgit à l’écran, avec le son."))
                    .font(Ink.body(wide ? 19 : 17, .bold))
                    .foregroundStyle(Ink.paper)
                    .lineSpacing(3)
                    .frame(maxWidth: 330, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Flow(spacing: 14, lineSpacing: 12) {
                Button(L("Lancer la caméra")) { dojo.startCamera() }
                    .buttonStyle(CallToAction(compact: !wide))
                Button { dojo.showDemo() } label: {
                    Text(L("Voir la démo en grand"))
                        .font(Ink.body(16, .bold))
                        .underline()
                        .foregroundStyle(Ink.paper)
                        .padding(.vertical, 12).padding(.horizontal, 2)
                }
            }
            if !dojo.status.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(dojo.status)
                        .font(Ink.body(16, .bold))
                        .foregroundStyle(Ink.paper)
                        .fixedSize(horizontal: false, vertical: true)
                    if dojo.needsSettings {
                        Button(L("Ouvrir les réglages")) {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                        .buttonStyle(Chip())
                    }
                }
                .padding(.leading, dojo.statusWarn ? 12 : 0)
                .overlay(alignment: .leading) { if dojo.statusWarn { Rectangle().fill(Ink.hot).frame(width: 4) } }
                .frame(maxWidth: 440, alignment: .leading)
            }
            Guide(title: true)
            Text(L("Tout se passe sur ton appareil. Aucune image n’est envoyée ni conservée."))
                .font(Ink.body(14))
                .foregroundStyle(Ink.dim)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
    }
}

/// « KIAI », penché, avec son ombre vermillon.
struct Title: View {
    let size: CGFloat
    var body: some View {
        let lean = CGFloat(tan(9 * Double.pi / 180))
        ZStack(alignment: .topLeading) {
            Text("KIAI").foregroundStyle(Ink.hot).offset(x: size * 0.045, y: size * 0.045)
            Text("KIAI").foregroundStyle(Ink.paper)
        }
        .font(.custom(KiaiFont.name, fixedSize: size))
        .lineLimit(1)
        .fixedSize()
        .frame(height: size * 0.92)
        .transformEffect(CGAffineTransform(a: 1, b: 0, c: -lean, d: 1, tx: lean * size * 0.92, ty: 0))
        .padding(.trailing, size * 0.12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kiai")
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - La liste des techniques et les réglages

struct Guide: View {
    @EnvironmentObject private var dojo: Dojo
    var title: Bool

    private struct Choice: Identifiable {
        let id: String
        let label: String
    }
    private static let energies = [
        Choice(id: "auto", label: "Selon la technique"), Choice(id: "azur", label: "Azur"), Choice(id: "jade", label: "Jade"),
        Choice(id: "violet", label: "Violet"), Choice(id: "rose", label: "Rose"), Choice(id: "or", label: "Or"),
        Choice(id: "braise", label: "Braise"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if title {
                Text(L("Quinze techniques, gestes et mudras"))
                    .font(Ink.display(15))
                    .foregroundStyle(Ink.dim)
                    .padding(.bottom, 8)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 2) {
                ForEach(TECHS, id: \.id) { tech in
                    if dojo.mode == .live {
                        row(tech)
                    } else {
                        Button { dojo.show(tech.id) } label: { row(tech) }
                            .buttonStyle(.plain)
                            .accessibilityHint(L("Voir ce geste dans la démo"))
                    }
                }
            }
            Text(L("Couleur d’énergie"))
                .font(Ink.body(14, .bold))
                .foregroundStyle(Ink.dim)
                .padding(.top, 18).padding(.bottom, 8)
            Flow {
                ForEach(Guide.energies) { item in
                    Button { dojo.energy = item.id } label: { swatch(item.id, L(item.label)) }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(dojo.energy == item.id ? .isSelected : [])
                }
            }
            Button { dojo.skeleton.toggle() } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Rectangle().fill(dojo.skeleton ? Ink.hot : Color.clear)
                        Rectangle().strokeBorder(dojo.skeleton ? Ink.hot : Ink.dim, lineWidth: 2)
                        if dojo.skeleton {
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .black)).foregroundStyle(Color.white)
                        }
                    }
                    .frame(width: 18, height: 18)
                    Text(L("Afficher le suivi des mains")).font(Ink.body(15, .bold)).foregroundStyle(Ink.paper)
                }
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
            .accessibilityAddTraits(dojo.skeleton ? .isSelected : [])
        }
    }

    private func row(_ tech: Tech) -> some View {
        let on = dojo.activeTech == tech.id
        return HStack(alignment: .center, spacing: 12) {
            Picto(id: tech.id)
            VStack(alignment: .leading, spacing: 2) {
                Text(L(tech.name)).font(Ink.display(15)).foregroundStyle(Ink.paper)
                Text(L(tech.how)).font(Ink.body(14)).foregroundStyle(on ? Ink.paper : Ink.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 6).padding(.leading, 8).padding(.trailing, 10)
        .background(on ? Ink.paper.opacity(0.09) : Color.clear)
        .overlay(alignment: .leading) { Rectangle().fill(on ? Ink.hot : Color.clear).frame(width: 4).offset(x: -4) }
        .padding(.leading, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func swatch(_ key: String, _ label: String) -> some View {
        let picked = dojo.energy == key
        return HStack(spacing: 7) {
            Group {
                if key == "auto" {
                    Circle().fill(AngularGradient(colors: [Ink.color(.bytes(70, 200, 255)), Ink.color(.bytes(90, 255, 190)),
                                                           Ink.color(.bytes(255, 215, 90)), Ink.color(.bytes(255, 110, 170)),
                                                           Ink.color(.bytes(205, 130, 255)), Ink.color(.bytes(70, 200, 255))], center: .center))
                } else {
                    let c = Ink.color(energyColor(key).main)
                    Circle().fill(c).shadow(color: c.opacity(0.9), radius: 4)
                }
            }
            .frame(width: 13, height: 13)
            Text(label).font(Ink.body(14, .bold)).foregroundStyle(Ink.paper)
        }
        .padding(.vertical, 8).padding(.leading, 9).padding(.trailing, 11)
        .background(picked ? Ink.paper.opacity(0.08) : Color.clear)
        .overlay(Rectangle().strokeBorder(picked ? Ink.paper : Ink.rule, lineWidth: 2))
        .contentShape(Rectangle())
    }
}

// MARK: - Pendant le jeu

struct PlayScreen: View {
    @EnvironmentObject private var dojo: Dojo
    let size: CGSize
    let safe: EdgeInsets
    let half: Bool

    var body: some View {
        if half {
            // Posé à demi ouvert : l'image en haut, les commandes et la liste des techniques sur la moitié à plat.
            VStack(spacing: 0) {
                // La consigne en haut de l'image : en bas, elle couvrirait le nom de la technique.
                VStack {
                    hintView.padding(.top, max(12, safe.top + 4))
                    Spacer(minLength: 0)
                }
                .frame(width: size.width, height: size.height / 2)
                VStack(alignment: .leading, spacing: 10) {
                    bar(small: true)
                    ScrollView(.vertical, showsIndicators: false) { Guide(title: false).padding(.bottom, 12) }
                }
                .padding(.top, 12)
                .padding(.leading, max(14, safe.leading + 8)).padding(.trailing, max(14, safe.trailing + 8))
                .padding(.bottom, max(10, safe.bottom))
                .frame(width: size.width, height: size.height / 2, alignment: .top)
                .background(Ink.ink)
                .overlay(alignment: .top) { Rectangle().fill(Ink.paper).frame(height: 3) }
            }
        } else {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 2) {
                    bar(small: size.width < 500)
                        .padding(.top, max(12, safe.top + 4))
                        .padding(.leading, max(12, safe.leading + 4))
                        .padding(.trailing, free < size.width ? 12 : max(12, safe.trailing + 4))
                    hintView
                    Spacer(minLength: 0)
                }
                .frame(width: free)
                .frame(maxWidth: .infinity, alignment: .leading)
                if dojo.panelOpen { panel }
            }
            .frame(width: size.width, height: size.height)
        }
    }

    @ViewBuilder
    private var hintView: some View {
        if !dojo.hint.isEmpty {
            Text(dojo.hint)
                .font(Ink.body(16, .bold))
                .foregroundStyle(Ink.paper)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 8).padding(.horizontal, 14)
                .background(Ink.ink.opacity(0.84))
                .overlay(Rectangle().strokeBorder(Ink.paper, lineWidth: 2))
                .frame(maxWidth: min(free * 0.92, 560))
                .padding(.horizontal, 12)
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    /// Le panneau des techniques : une colonne à droite s'il reste de quoi loger les commandes à côté, sinon tout l'écran.
    private var panelWidth: CGFloat { size.width - 400 >= 300 ? 400 : size.width }

    /// La largeur que le panneau laisse aux commandes et à la consigne.
    private var free: CGFloat { dojo.panelOpen && !half ? max(size.width - panelWidth, 0) : size.width }

    private func bar(small: Bool) -> some View {
        Flow(spacing: small ? 6 : 8, lineSpacing: small ? 6 : 8) {
            Button(L("Accueil")) { dojo.goHome() }.buttonStyle(Chip(small: small))
            if dojo.mode == .live {
                HStack(spacing: 8) {
                    Blink()
                    Text(L("Caméra active")).font(Ink.body(13, .bold)).foregroundStyle(Ink.paper).lineLimit(1).fixedSize()
                }
                .padding(.vertical, 11).padding(.horizontal, 11)
                .background(Ink.ink.opacity(0.8))
                .accessibilityElement(children: .combine)
            }
            Button(dojo.muted ? L("Son coupé") : L("Son")) { dojo.sound.start(); dojo.muted.toggle() }
                .buttonStyle(Chip(on: !dojo.muted, small: small))
            if dojo.mode == .live && dojo.canFlip {
                Button(L("Changer de caméra")) { dojo.flipCamera() }.buttonStyle(Chip(small: small))
            }
            if !half {
                Button(L("Techniques")) { dojo.panelOpen.toggle() }.buttonStyle(Chip(on: dojo.panelOpen, small: small))
            }
            Button(L("Photo")) { dojo.takePhoto() }.buttonStyle(Chip(small: small))
            Button(dojo.recording ? "\(L("Arrêter")) 0:\(String(format: "%02d", dojo.recSeconds))" : L("Filmer")) { dojo.toggleRecording() }
                .buttonStyle(Chip(alert: dojo.recording, small: small))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var panel: some View {
        let width = panelWidth
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("Techniques")).font(Ink.display(18)).foregroundStyle(Ink.paper).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(L("Fermer")) { dojo.panelOpen = false }.buttonStyle(Chip())
            }
            ScrollView(.vertical, showsIndicators: false) { Guide(title: false).padding(.bottom, 28) }
        }
        .padding(.top, max(14, safe.top + 6))
        .padding(.leading, 18)
        .padding(.trailing, max(18, safe.trailing + 8))
        .frame(width: width, height: size.height, alignment: .top)
        .background(Ink.ink)
        .overlay(alignment: .leading) { Rectangle().fill(Ink.paper).frame(width: 3) }
        .transition(.move(edge: .trailing))
    }
}

/// Le point rouge qui clignote quand la caméra tourne.
struct Blink: View {
    @State private var low = false
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        Circle().fill(Ink.hot).frame(width: 9, height: 9)
            .opacity(low && !calm ? 0.25 : 1)
            .onAppear { withAnimation(.linear(duration: 0.7).repeatForever(autoreverses: true)) { low = true } }
            .accessibilityHidden(true)
    }
}

// MARK: - L'écran extérieur de l'iPhone Duo

/// Ce que voit la personne filmée sur l'écran extérieur : elle-même, avec les effets, comme dans un miroir.
struct OuterMirror: UIViewRepresentable {
    let dojo: Dojo

    final class Painter: NSObject, MTKViewDelegate {
        let dojo: Dojo
        init(dojo: Dojo) { self.dojo = dojo }
        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
        func draw(in view: MTKView) {
            guard let drawable = view.currentDrawable else { return }
            dojo.renderer?.show(on: drawable, mirror: dojo.camera.position == .back)
        }
    }

    func makeCoordinator() -> Painter { Painter(dojo: dojo) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: dojo.renderer?.device)
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 30
        view.isUserInteractionEnabled = false
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {}
}
