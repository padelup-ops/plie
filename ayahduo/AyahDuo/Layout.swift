import SwiftUI
import UIKit

// La mise en page suit l'écran, pas l'appareil.
// Écran étroit (iPhone, iPhone Duo fermé) : une colonne, les onglets en bas.
// Écran large (iPhone Duo ouvert, iPad) : les onglets en colonne à gauche et deux pages côte à côte ; sur l'iPhone
// Duo ouvert, la séparation des deux pages tombe sur la pliure.
// On plie et on déplie pendant que l'appli tourne : ce que l'on faisait (la séance, l'enregistrement) est gardé par
// l'écran lui-même, au-dessus des pages, et ne se perd pas quand elles changent de place.

struct Screen: Equatable {
    var size = CGSize(width: 393, height: 852)
    /// L'iPhone Duo, fermé ou ouvert.
    var duo = false
    /// L'appareil photo qui mord sur l'écran (iPhone Duo fermé), dans les coordonnées de l'écran.
    var camera: CGRect?

    /// Assez large pour deux pages et la colonne des onglets (iPhone Duo ouvert, iPad). Un iPad mini tenu droit
    /// (744 points) ne l'est pas : il garde la colonne unique d'un iPhone.
    var wide: Bool { size.width >= 780 && size.height >= 480 }
    /// Large et couché : un livre ouvert, deux pages de part et d'autre du milieu.
    var book: Bool { wide && size.width > size.height }
    /// Peu de hauteur (iPhone Duo, petits iPhone) : les images se font plus petites.
    var short: Bool { size.height < 720 }
    /// L'iPhone Duo ouvert : une pliure au milieu, rien ne doit se toucher dessus.
    var split: Bool { duo && book }
    /// L'iPhone Duo dont on connaît la forme (fermé et tenu droit, ou ouvert) : le système y réserve à droite la
    /// colonne de l'appareil photo, 84 points, que l'appli reprend.
    var reclaim: Bool { duo && (cameraGap > 0 || split) }

    /// Sur un iPad, les écrans d'une seule colonne (le premier lancement, la séance, la question posée au parent)
    /// sont dessinés pour un écran de 760 points de petit côté, puis agrandis d'un bloc : sur un grand iPad tout y
    /// est plus grand, les textes comme les boutons.
    var zoom: CGFloat {
        guard !duo, UIDevice.current.userInterfaceIdiom == .pad else { return 1 }
        return min(1.4, max(1, min(size.width, size.height) / 760))
    }

    /// L'écran tel que le voit ce qui est agrandi `zoom` fois.
    func seen(at zoom: CGFloat) -> Screen {
        var screen = self
        screen.size = CGSize(width: size.width / zoom, height: size.height / zoom)
        return screen
    }

    /// La colonne des onglets, à gauche d'un écran large.
    var rail: CGFloat { wide ? 92 : 0 }

    /// La page de gauche d'un écran large ; sur l'iPhone Duo, elle s'arrête à la pliure.
    var leftPage: CGFloat {
        guard wide else { return 0 }
        if duo { return size.width / 2 - rail }
        // Un iPad de 11 pouces tenu droit : la page de gauche prend ce qu'il faut à l'en-tête, tant que le chemin
        // garde ses 380 points (la lanterne à côté du nœud du moment).
        let room = size.width - rail
        return min(440, max(room * 0.42, min(360, room - 380)))
    }

    /// Sur l'iPhone Duo l'appli prend tout l'écran : la première rangée commence ici, à la hauteur de l'appareil photo.
    var lift: CGFloat { duo ? 18 : 0 }

    /// La place à laisser à droite de la première rangée, quand l'appareil photo est dans le coin en haut à droite.
    var cameraGap: CGFloat {
        guard let c = camera, c.minY < 90, c.midX > size.width * 0.6, c.minX > 200 else { return 0 }
        return max(0, size.width - c.minX + 6)
    }

    /// Les deux écrans de l'iPhone Duo sont presque carrés (466 × 678 fermé, 951 × 669 ouvert) ; un iPhone classique
    /// est bien plus allongé.
    static func looksLikeDuo(_ size: CGSize) -> Bool {
        let short = min(size.width, size.height), long = max(size.width, size.height)
        guard short > 0, UIDevice.current.userInterfaceIdiom == .phone else { return false }
        return short >= 430 && long / short < 1.75
    }

    /// Avant la première mesure : la taille de l'écran de l'appareil.
    static func first() -> Screen {
        var screen = Screen()
        let size = UIScreen.main.bounds.size
        if size.width > 0 {
            screen.size = size
            screen.duo = looksLikeDuo(size)
        }
        return screen
    }

    static func measure(_ geo: GeometryProxy) -> Screen {
        var screen = Screen()
        screen.size = geo.size
        screen.duo = looksLikeDuo(geo.size)
        guard screen.duo else { return screen }
        screen.camera = Fold.camera(geo)
        // iPhone Duo fermé, tenu droit : si le système ne dit rien, l'appareil photo est dans le coin en haut à droite.
        if screen.camera == nil, geo.size.width < 560, geo.size.height > geo.size.width {
            screen.camera = CGRect(x: geo.size.width - 64, y: 28, width: 38, height: 38)
        }
        return screen
    }
}

enum Fold {
    /// L'appareil photo qui mord sur l'écran, tel que le système l'annonce.
    static func camera(_ geo: GeometryProxy) -> CGRect? {
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            let frames = geo.reservedRegions(kind: .occlusion).filter(\.isActive).map(\.frame)
            return frames.first { $0.width > 4 && $0.height > 4 }
        }
        #endif
        return nil
    }
}

private struct ScreenKey: EnvironmentKey { static let defaultValue = Screen() }

extension EnvironmentValues {
    var screen: Screen {
        get { self[ScreenKey.self] }
        set { self[ScreenKey.self] = newValue }
    }
}

/// Mesure l'écran entier, marges comprises, et le donne à tout ce qui est dessous (les écrans présentés aussi).
private struct Measured: ViewModifier {
    @State private var screen = Screen.first()

    func body(content: Content) -> some View {
        content
            .environment(\.screen, screen)
            .background {
                GeometryReader { geo in
                    Color.clear.onChange(of: Screen.measure(geo), initial: true) { _, new in
                        screen = new
                        Launch.screen = new
                    }
                }
                .ignoresSafeArea()
            }
    }
}

/// Le cadre d'un écran entier (l'appli, la séance, l'espace parent). Sur l'iPhone Duo il va jusqu'en haut de l'écran :
/// l'heure du système se retire et la première rangée se range à côté de l'appareil photo.
/// Fermé et tenu droit, l'iPhone Duo réserve sinon toute la colonne sous l'appareil photo (84 points sur 466) :
/// l'appli la reprend, seule la première rangée s'écarte.
private struct StageFrame: ViewModifier {
    @Environment(\.screen) private var screen

    func body(content: Content) -> some View {
        let edges: Edge.Set = !screen.duo ? [] : (screen.reclaim ? [.top, .trailing] : .top)
        content
            .safeAreaPadding(.top, screen.lift)
            .ignoresSafeArea(.container, edges: edges)
            .statusBarHidden(screen.duo)
    }
}

/// Une page dans une pile de navigation (l'espace parent). Le système y redonne à chaque page la colonne qu'il
/// réserve sous l'appareil photo de l'iPhone Duo : la page la reprend, comme le reste de l'appli.
private struct FullWidth: ViewModifier {
    @Environment(\.screen) private var screen

    func body(content: Content) -> some View {
        content.ignoresSafeArea(.container, edges: screen.reclaim ? .trailing : [])
    }
}

/// Le contenu d'un écran d'une seule colonne, agrandi sur un iPad (voir `Screen.zoom`). Le fond de l'écran reste
/// dehors : il va jusqu'aux bords. Sur un iPhone, rien ne change.
private struct Zoomed: ViewModifier {
    @Environment(\.screen) private var screen

    func body(content: Content) -> some View {
        if UIDevice.current.userInterfaceIdiom == .pad {
            let zoom = screen.zoom
            GeometryReader { geo in
                content
                    .environment(\.screen, screen.seen(at: zoom))
                    .frame(width: geo.size.width / zoom, height: geo.size.height / zoom)
                    .scaleEffect(zoom)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
        } else {
            content
        }
    }
}

/// Une feuille (l'abonnement, la fiche d'un enfant). Sur l'iPhone Duo une feuille tombe mal : fermé, elle laisse au
/// système la colonne de l'appareil photo ; ouvert, elle se pose sur la pliure. Elle y prend donc tout l'écran, et
/// son contenu se range comme les autres écrans. Plié ou déplié, c'est la même présentation : rien ne se referme.
private struct Panel<Sheet: View>: ViewModifier {
    @Environment(\.screen) private var screen
    @Binding var shown: Bool
    var sheet: () -> Sheet

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: Binding(get: { shown && !screen.duo }, set: { if !$0 { shown = false } })) { sheet() }
            .fullScreenCover(isPresented: Binding(get: { shown && screen.duo }, set: { if !$0 { shown = false } })) { sheet().stage() }
    }
}

private struct ItemPanel<Item: Identifiable, Sheet: View>: ViewModifier {
    @Environment(\.screen) private var screen
    @Binding var item: Item?
    var sheet: (Item) -> Sheet

    func body(content: Content) -> some View {
        content
            .sheet(item: Binding(get: { screen.duo ? nil : item }, set: { if $0 == nil { item = nil } })) { sheet($0) }
            .fullScreenCover(item: Binding(get: { screen.duo ? item : nil }, set: { if $0 == nil { item = nil } })) { sheet($0).stage() }
    }
}

/// Une colonne de lecture (le premier lancement, l'espace parent). Sur l'iPhone Duo ouvert elle ne peut pas rester
/// au milieu, à cheval sur la pliure : elle prend la page de droite, et celle de gauche porte une image.
/// La colonne garde sa place dans l'arbre des vues : plier ou déplier ne lui fait rien perdre.
private struct RightPage<Art: View>: ViewModifier {
    @Environment(\.screen) private var screen
    var art: Art

    func body(content: Content) -> some View {
        HStack(spacing: 0) {
            if screen.split { art.frame(maxWidth: .infinity, maxHeight: .infinity) }
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// La première rangée d'un écran : elle laisse sa place à l'appareil photo de l'iPhone Duo fermé.
private struct BesideCamera: ViewModifier {
    @Environment(\.screen) private var screen
    var own: CGFloat

    func body(content: Content) -> some View {
        content.padding(.trailing, max(own, screen.cameraGap))
    }
}

extension View {
    func measured() -> some View { modifier(Measured()) }
    func stage() -> some View { modifier(StageFrame()) }
    func besideCamera(_ own: CGFloat = 0) -> some View { modifier(BesideCamera(own: own)) }

    func rightPage<Art: View>(@ViewBuilder art: () -> Art) -> some View { modifier(RightPage(art: art())) }
    func fullWidth() -> some View { modifier(FullWidth()) }
    func zoomed() -> some View { modifier(Zoomed()) }

    /// Une feuille par-dessus l'écran ; sur l'iPhone Duo, un écran entier (voir `Panel`).
    func panel<Sheet: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Sheet) -> some View {
        modifier(Panel(shown: isPresented, sheet: content))
    }

    func panel<Item: Identifiable, Sheet: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> Sheet) -> some View {
        modifier(ItemPanel(item: item, sheet: content))
    }

    /// Une colonne de lecture : sur un écran large elle ne s'étire pas, elle reste au milieu.
    func column(_ width: CGFloat = 600) -> some View {
        frame(maxWidth: width).frame(maxWidth: .infinity)
    }
}

/// Deux pages côte à côte sur un écran large. Celle de gauche a sa largeur (jusqu'à la pliure sur l'iPhone Duo),
/// celle de droite prend le reste. Un trait les sépare, sauf sur l'iPhone Duo où la pliure s'en charge.
struct Pages<Left: View, Right: View>: View {
    @Environment(\.screen) private var screen
    var line: Color
    var left: Left
    var right: Right

    init(line: Color = Look.line, @ViewBuilder left: () -> Left, @ViewBuilder right: () -> Right) {
        self.line = line
        self.left = left()
        self.right = right()
    }

    var body: some View {
        HStack(spacing: 0) {
            left.frame(width: screen.leftPage).frame(maxHeight: .infinity, alignment: .top)
            if !screen.duo { Rectangle().fill(line).frame(width: 2).ignoresSafeArea() }
            right.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }
}

/// Un temps d'écran en quatre morceaux : son titre, ce qui l'annonce (la lanterne et sa consigne), ce qui se lit, et
/// ses boutons.
/// Écran étroit : l'un sous l'autre ; le milieu défile, les boutons restent en bas.
/// Livre ouvert (iPhone Duo ouvert, iPad couché) : le titre et l'annonce sur la page de gauche, la lecture et les
/// boutons sur celle de droite. Rien ne se touche sur la pliure.
struct Spread<Head: View, Lead: View, Main: View, Foot: View>: View {
    @Environment(\.screen) private var screen
    var spacing: CGFloat
    var inset: CGFloat
    var head: Head
    var lead: Lead
    var main: Main
    var foot: Foot

    init(spacing: CGFloat = 16, inset: CGFloat = 20, @ViewBuilder head: () -> Head, @ViewBuilder lead: () -> Lead,
         @ViewBuilder main: () -> Main, @ViewBuilder foot: () -> Foot) {
        self.spacing = spacing
        self.inset = inset
        self.head = head()
        self.lead = lead()
        self.main = main()
        self.foot = foot()
    }

    var body: some View {
        if screen.book {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    head.frame(maxWidth: 520)
                    page { lead }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(spacing: 0) {
                    page { main }
                    foot.frame(maxWidth: 520)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            VStack(spacing: 0) {
                head
                ScrollView {
                    VStack(spacing: spacing) {
                        lead
                        main
                    }
                    .padding(.horizontal, inset)
                    .padding(.top, 10)
                    .padding(.bottom, 18)
                    .frame(maxWidth: .infinity)
                }
                foot
            }
            .column()
        }
    }

    /// Une page du livre : ce qu'elle porte est au milieu de la page, et défile s'il est plus haut qu'elle.
    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let inner = content()
        return GeometryReader { geo in
            ScrollView {
                VStack(spacing: spacing) { inner }
                    .padding(.horizontal, inset)
                    .padding(.vertical, 12)
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
        }
    }
}
