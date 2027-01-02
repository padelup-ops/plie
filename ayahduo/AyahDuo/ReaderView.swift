import SwiftUI

// Lire et écouter librement : toutes les sourates de l'appli, leur texte, leur sens, leur récitation.
// Cet écran est toujours ouvert à tous : le texte du Coran n'est jamais payant.
//
// Sur le plâtre, comme une page : la liste est une table des matières, sans cartes ; une sourate s'ouvre sous son
// cartouche, comme en tête de page dans un mushaf, et ses versets se suivent, séparés d'un filet.

struct ReaderView: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav

    var body: some View {
        if let id = nav.reading, let surah = store.surah(id) {
            SurahPage(surah: surah).id(id)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(tr("Read", "Lire")).font(Look.display(38)).foregroundStyle(Look.ink)
                    Text(tr("Every surah here is free to read and to listen to, always.", "Chaque sourate se lit et s'écoute ici gratuitement, toujours."))
                        .font(Look.font(15, .medium)).foregroundStyle(Look.ash)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)
                        .padding(.bottom, 16)
                    Hairline()
                    ForEach(store.library.surahs) { surah in
                        Button {
                            Feel.press(0.4)
                            nav.reading = surah.id
                        } label: {
                            HStack(spacing: 14) {
                                // Le numéro de la sourate, dans une étoile en contour.
                                Text(String(surah.id))
                                    .font(Look.display(13))
                                    .foregroundStyle(Look.cobalt)
                                    .frame(width: 38, height: 38)
                                    .background(Khatam().stroke(Look.cobalt, lineWidth: 1.6).padding(1))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(surah.name).font(Look.font(18, .heavy)).foregroundStyle(Look.ink).lineLimit(1).minimumScaleFactor(0.7)
                                    Text(surah.title(Lang.app) + " · " + count(surah.verses.count, "verse", "verset"))
                                        .font(Look.font(14, .medium)).foregroundStyle(Look.ash).lineLimit(1).minimumScaleFactor(0.7)
                                }
                                Spacer(minLength: 6)
                                Text(surah.ar).font(Look.arabic(24)).foregroundStyle(Look.ink).lineLimit(1).accessibilityHidden(true)
                            }
                            .padding(.vertical, 9)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(Press())
                        Hairline()
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
            .plaster()
        }
    }
}

struct SurahPage: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(Sound.self) private var sound
    var surah: Surah

    @State private var playing: Task<Void, Never>?
    @State private var current: Int?
    @State private var offline = false

    private func tag(_ n: Int) -> String { "r\(surah.id)-\(n)" }

    /// Fait entendre les versets à partir de `first`, l'un après l'autre (ou un seul).
    private func play(from first: Int, all: Bool) {
        stop()
        playing = Task {
            for verse in surah.verses where verse.n >= first {
                if Task.isCancelled { break }
                current = verse.n
                let url = await Recitations.fetch(Recitation.verse(surah.id, verse.n), Recitation.verseFile(surah.id, verse.n))
                if Launch.shot == nil { offline = url == nil }
                guard !Task.isCancelled, await sound.play(url, tag: tag(verse.n)), all else { break }
            }
            if !Task.isCancelled { current = nil }
        }
    }

    private func stop() {
        playing?.cancel()
        playing = nil
        sound.stop()
        current = nil
    }

    /// Le titre dans son cartouche, puis le nom, le sens, et le carreau pour écouter toute la sourate.
    private var heading: some View {
        VStack(alignment: .leading, spacing: 16) {
            ZStack {
                Cartouche().fill(Look.cobalt)
                Cartouche().stroke(Look.saffron, lineWidth: 1.5).padding(7)
                HStack(spacing: 8) {
                    Khatam().fill(Look.saffron).frame(width: 18, height: 18)
                    Text(surah.ar)
                        .font(Look.arabic(38))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity)
                    Khatam().fill(Look.saffron).frame(width: 18, height: 18)
                }
                .padding(.horizontal, 42)
            }
            .frame(height: 88)
            .accessibilityHidden(true)
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(surah.name).font(Look.display(28)).foregroundStyle(Look.ink).lineLimit(1).minimumScaleFactor(0.7)
                    Text(surah.title(Lang.app) + " · " + count(surah.verses.count, "verse", "verset"))
                        .font(Look.font(15, .medium)).foregroundStyle(Look.ash).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 6)
                Button {
                    if current == nil { play(from: 1, all: true) } else { stop() }
                } label: {
                    Image(systemName: current == nil ? "play.fill" : "stop.fill").font(.system(size: 17, weight: .bold))
                }
                .buttonStyle(Tile(glaze: .cobalt, height: 52, radius: 15, wide: false))
                .accessibilityLabel(current == nil ? tr("Listen to the surah", "Écouter la sourate") : tr("Stop", "Arrêter"))
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                IconTile(icon: "chevron.left", label: tr("Back", "Retour"), size: 46) {
                    stop()
                    nav.reading = nil
                }
                Spacer(minLength: 6)
                // Pendant l'écoute, la page suit le verset : de quoi arrêter reste toujours sous la main.
                if current != nil {
                    IconTile(icon: "stop.fill", label: tr("Stop", "Arrêter"), size: 46, glaze: .cobalt) { stop() }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 8)
            if offline {
                Label(tr("No connection: the recitation can't play right now.", "Pas de connexion : la récitation ne peut pas jouer pour l'instant."), systemImage: "wifi.slash")
                    .font(Look.font(13, .semibold)).foregroundStyle(Look.ink)
                    .padding(10).frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.brick.opacity(0.16)))
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        heading.padding(.top, 6)
                        Hairline().padding(.top, 18)
                        if let opening = surah.basmala {
                            ArabicText(text: opening, size: 26, color: Look.ink.opacity(0.55)).padding(.top, 8)
                        }
                        ForEach(surah.verses) { verse in
                            VerseLine(verse: verse, playing: current == verse.n) {
                                if current == verse.n { stop() } else { play(from: verse.n, all: false) }
                            }
                            .id(verse.n)
                            Hairline()
                        }
                        Credits()
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                }
                .onChange(of: current) { _, n in
                    if let n { withAnimation { proxy.scrollTo(n, anchor: .center) } }
                }
            }
        }
        .plaster()
        .onDisappear(perform: stop)
    }
}

/// Un verset à lire : son numéro dans une étoile, le texte arabe, la translittération, le sens. Pas de carte : un
/// filet le sépare du suivant. Celui qui se fait entendre se pose sur un fond safran. On l'écoute en le touchant.
private struct VerseLine: View {
    var verse: Verse
    var playing: Bool
    var play: () -> Void

    /// Un verset long s'écrit un peu plus petit.
    private var size: CGFloat {
        let n = verse.words.count
        return n > 14 ? 28 : n > 7 ? 32 : 36
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(String(verse.n))
                    .font(Look.display(13))
                    .foregroundStyle(Look.cobalt)
                    .frame(width: 30, height: 30)
                    .background(Khatam().stroke(Look.cobalt, lineWidth: 1.6).padding(1))
                Spacer()
                Image(systemName: playing ? "speaker.wave.3.fill" : "speaker.wave.2")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(playing ? Look.saffronDeep : Look.faint)
            }
            ArabicText(text: verse.ar, size: size, color: Look.ink)
            Text(verse.tl)
                .font(Look.font(16, .bold)).foregroundStyle(Look.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(verse.meaning(Lang.app))
                .font(Look.font(16, .regular)).foregroundStyle(Look.ash)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            if let note = verse.note(Lang.app) {
                Text(note)
                    .font(Look.font(12, .regular)).foregroundStyle(Look.ash)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(playing ? Look.saffron.opacity(0.16) : Color.clear))
        // Le fond safran déborde un peu dans la marge : le texte, lui, reste aligné sur la page.
        .padding(.horizontal, -10)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture(perform: play)
        .animation(.smooth(duration: 0.25), value: playing)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// D'où viennent le texte, les traductions et la récitation (le détail est dans l'espace parent).
struct Credits: View {
    @Environment(FamilyStore.self) private var store

    var body: some View {
        VStack(spacing: 3) {
            Text(tr("Quran text: Tanzil Project (tanzil.net)", "Texte du Coran : Tanzil Project (tanzil.net)"))
            if Lang.app == .fr {
                Text("Traduction : Rachid Maach, QuranEnc.com")
            } else {
                Text("Translation by Talal Itani, ClearQuran.com")
            }
            Text(tr("Recitation: \(Recitation.reciter). Quran data provided by Quran Foundation.",
                    "Récitation : \(Recitation.reciter). Quran data provided by Quran Foundation."))
        }
        .font(Look.font(11, .medium))
        .foregroundStyle(Look.ash)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
    }
}
