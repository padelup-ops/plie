import AVKit
import SwiftUI

// MARK: - La place des annonces sur l'accueil
//
// Une seule carte à la fois, fermée d'une croix : d'abord RetroFold, notre console de poche pour le Duo, puis
// Foldboard. Les deux restent dans les Réglages (« Aussi pour ton Duo »).

enum RetroFoldPromoRule {
    static let key = "retrofoldPromoHidden"
    static let appURL = URL(string: "https://apps.apple.com/app/id6836120890")!
    static var shouldShow: Bool { !UserDefaults.standard.bool(forKey: key) }
    static func hide() { UserDefaults.standard.set(true, forKey: key) }
}

/// Deskbread : notre petit pied, collé ou aimanté, qui empêche le Duo posé à plat de basculer sur ses caméras.
/// Précommandes ouvertes sur deskbread.com (rien à payer). La vidéo est servie par le site de Foldly (pas dans l'app).
enum DeskbreadRule {
    static let key = "deskbreadPromoHidden"
    static let siteURL = URL(string: "https://deskbread.com/?utm_source=foldly&utm_medium=app")!
    static var videoURL: URL {
        let lang = Locale.current.language.languageCode?.identifier ?? "en"
        let v = ["fr", "ja", "zh"].contains(lang) ? lang : "en"
        return URL(string: "https://foldly.netlify.app/deskbread/video/deskbread-promo-\(v).mp4")!
    }
    static var shouldShow: Bool { !UserDefaults.standard.bool(forKey: key) }
    static func hide() { UserDefaults.standard.set(true, forKey: key) }
}

/// La nouveauté de la 1.0.35 : le certificat de pliage pour la revente. En premier, jusqu'à ce qu'on l'ouvre ou la ferme.
enum CertificatePromoRule {
    static let key = "certificatePromoHidden"
    static var shouldShow: Bool { !UserDefaults.standard.bool(forKey: key) }
    static func hide() { UserDefaults.standard.set(true, forKey: key) }
}

enum PromoSlot {
    case certificate, deskbread, foldboard, retrofold

    static var current: PromoSlot? {
        if CertificatePromoRule.shouldShow { return .certificate }
        // Deskbread d'abord (les précommandes), puis RetroFold, puis Foldboard pour ceux qui ne l'ont pas encore fermée.
        if DeskbreadRule.shouldShow { return .deskbread }
        if RetroFoldPromoRule.shouldShow { return .retrofold }
        if FoldboardPromoRule.shouldShow { return .foldboard }
        return nil
    }
    static var shouldShow: Bool { current != nil }
    static var url: URL {
        switch current {
        case .deskbread?: return DeskbreadRule.siteURL
        case .retrofold?: return RetroFoldPromoRule.appURL
        default: return FoldboardPromoRule.url
        }
    }
    static func hide() {
        switch current {
        case .certificate?: CertificatePromoRule.hide()
        case .deskbread?: DeskbreadRule.hide()
        case .foldboard?: FoldboardPromoRule.hide()
        case .retrofold?: RetroFoldPromoRule.hide()
        case nil: break
        }
    }
    /// Le titre court (thème Minimal).
    static var title: Text {
        switch current {
        case .certificate?: return Text("New: the fold certificate")
        case .deskbread?: return Text("Deskbread: your Duo, finally steady")
        case .retrofold?: return Text("New: RetroFold")
        default: return FoldboardPromoRule.pack ? Text("Duo Pack: Foldboard Pro for €1.99") : Text("New: Foldboard")
        }
    }
}

struct PromoSlotCard: View {
    var onOpen: () -> Void
    var onHide: () -> Void

    var body: some View {
        switch PromoSlot.current {
        case .certificate?:
            CertificatePromo(onOpen: onOpen, onHide: onHide)
        case .deskbread?:
            DeskbreadPromo(onOpen: onOpen, onHide: onHide)
        case .retrofold?:
            RetroFoldPromo(onOpen: onOpen, onHide: onHide)
        default:
            FoldboardPromo(onOpen: onOpen, onHide: onHide)
        }
    }
}

struct CertificatePromo: View {
    var onOpen: () -> Void
    var onHide: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title2)
                    .foregroundStyle(Color.dfAccent)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 4) {
                    Text("New: the fold certificate")
                        .font(.headline)
                    Text("Selling your Duo one day? Show the buyer how little its hinge was used: an image or a PDF with your folds, to add to your listing. A well-kept Duo sells for more.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button(action: onHide) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.dfFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Not now"))
            }
            Button(action: onOpen) {
                Label { Text("See my certificate") } icon: { Image(systemName: "checkmark.seal") }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(.dfAccent)
            .foregroundStyle(Color.dfOnAccent)
        }
    }
}

struct RetroFoldPromo: View {
    var onOpen: () -> Void
    var onHide: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "gamecontroller.fill")
                    .font(.title2)
                    .foregroundStyle(Color.dfAccent)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 4) {
                    Text("New: RetroFold")
                        .font(.headline)
                    Text("Our 90s pocket console for the Duo: pick a cartridge on the cover, unfold, play. The screen above the fold, the buttons below. 12 games.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button(action: onHide) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.dfFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Not now"))
            }
            Button(action: onOpen) {
                Label { Text("See RetroFold") } icon: { Image(systemName: "arrow.up.right") }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(.dfAccent)
            .foregroundStyle(Color.dfOnAccent)
        }
    }
}

struct DeskbreadPromo: View {
    var onOpen: () -> Void
    var onHide: () -> Void
    @State private var showVideo = false

    var body: some View {
        if Christmas.season { festive } else { plain }
    }

    /// Décembre : une carte de Noël, rouge, avec de la neige et un ruban, « le cadeau parfait ».
    private var festive: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Text("🎄 The perfect gift for a Duo owner")
                    .font(.caption.weight(.heavy))
                    .textCase(.uppercase)
                    .foregroundStyle(Color(red: 1, green: 0.86, blue: 0.45))
                Spacer(minLength: 8)
                Button(action: onHide) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(.white.opacity(0.15)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Not now"))
            }
            Text("Deskbread: your Duo, finally steady")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
            Text("Lay your Duo flat and it rocks on its camera bump. Deskbread is a small foot, stick-on or magnetic, that keeps it still. Pre-orders are open, nothing to pay today.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button { showVideo = true } label: {
                    Label { Text("Watch the video") } icon: { Image(systemName: "play.fill") }
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Capsule().strokeBorder(.white.opacity(0.7), lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                Button(action: onOpen) {
                    Label { Text("Pre-order") } icon: { Image(systemName: "gift.fill") }
                        .font(.headline)
                        .foregroundStyle(Color(red: 0.62, green: 0.05, blue: 0.13))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(.white))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background {
            ZStack {
                LinearGradient(colors: [Color(red: 0.78, green: 0.08, blue: 0.17), Color(red: 0.45, green: 0.03, blue: 0.1)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                // Le ruban doré, en diagonale.
                Rectangle()
                    .fill(Color(red: 1, green: 0.8, blue: 0.3).opacity(0.85))
                    .frame(width: 14)
                    .rotationEffect(.degrees(28))
                    .offset(x: 120)
                Snowfall().opacity(0.9).environment(\.colorScheme, .dark)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .sheet(isPresented: $showVideo) { DeskbreadVideoView() }
    }

    private var plain: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "iphone.gen3")
                    .font(.title2)
                    .foregroundStyle(Color.dfAccent)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Deskbread: your Duo, finally steady")
                        .font(.headline)
                    Text("Lay your Duo flat and it rocks on its camera bump. Deskbread is a small foot, stick-on or magnetic, that keeps it still. Pre-orders are open, nothing to pay today.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button(action: onHide) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.dfFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Not now"))
            }
            HStack(spacing: 10) {
                Button { showVideo = true } label: {
                    Label { Text("Watch the video") } icon: { Image(systemName: "play.fill") }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)
                .tint(.dfAccent)
                Button(action: onOpen) {
                    Label { Text("Pre-order") } icon: { Image(systemName: "arrow.up.right") }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .tint(.dfAccent)
                .foregroundStyle(Color.dfOnAccent)
            }
        }
        .sheet(isPresented: $showVideo) { DeskbreadVideoView() }
    }
}

/// La vidéo de Deskbread (25 s, carrée), dans la langue de l'utilisateur, avec le lien des précommandes.
struct DeskbreadVideoView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var player = AVPlayer(url: DeskbreadRule.videoURL)

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                VideoPlayer(player: player)
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                Text("Lay your Duo flat and it rocks on its camera bump. Deskbread is a small foot, stick-on or magnetic, that keeps it still. Pre-orders are open, nothing to pay today.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button { openURL(DeskbreadRule.siteURL) } label: {
                    Label { Text("Pre-order on deskbread.com") } icon: { Image(systemName: "arrow.up.right") }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.dfAccent)
                .foregroundStyle(Color.dfOnAccent)
                Spacer(minLength: 0)
            }
            .padding()
            .frame(maxWidth: 560)
            .navigationTitle(Text(verbatim: "Deskbread"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text("Done") }
                }
            }
            .onAppear { player.play() }
            .onDisappear { player.pause() }
        }
        .tint(.dfAccent)
    }
}
