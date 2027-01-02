import SwiftUI

// Lire et écouter librement : toutes les sourates de l'appli, leur texte, leur sens, leur récitation.
// Cet écran est toujours ouvert à tous : le texte du Coran n'est jamais payant.
//
// Sur le blanc du monde : la liste est une suite de lignes, chaque sourate avec son rond de couleur (la même que sur
// le chemin) ; une sourate s'ouvre sous un bandeau de sa couleur, et ses versets se suivent, séparés d'un filet.

/// La couleur d'une sourate : celle de son rang sur le chemin.
private func surahHue(_ surah: Int) -> Hue {
    Journey.path.firstIndex(of: surah).map { Look.unit($0) } ?? .grey
}

struct ReaderView: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav

    @Environment(\.screen) private var screen

    var body: some View {
        if screen.wide {
            // Écran large : la liste reste à gauche, la sourate choisie (la première, sinon) se lit à droite.
            let open = nav.reading.flatMap { store.surah($0) } ?? store.library.surahs.first
            Pages {
                list(selected: open?.id)
            } right: {
                if let open { SurahPage(surah: open).id(open.id) }
            }
            .backdrop()
        } else if let id = nav.reading, let surah = store.surah(id) {
            SurahPage(surah: surah).id(id)
        } else {
            list(selected: nil).column().backdrop()
        }
    }

    /// Toutes les sourates ; sur un écran large, celle qui est ouverte à côté est posée sur un fond bleu pâle.
    private func list(selected: Int?) -> some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(tr("Read", "Lire")).font(Look.display(32)).foregroundStyle(Look.ink).besideCamera()
                    Text(tr("Every surah here is free to read and to listen to, always.", "Chaque sourate se lit et s'écoute ici gratuitement, toujours."))
                        .font(Look.font(15, .medium)).foregroundStyle(Look.ash)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                        .padding(.bottom, 14)
                    Hairline()
                    ForEach(store.library.surahs) { surah in
                        let hue = surahHue(surah.id)
                        Button {
                            Feel.press(0.4)
                            nav.reading = surah.id
                        } label: {
                            HStack(spacing: 14) {
                                // Le numéro de la sourate, sur un rond de sa couleur.
                                Text(String(surah.id))
                                    .font(Look.caps(15))
                                    .foregroundStyle(hue.ink)
                                    .minimumScaleFactor(0.7)
                                    .frame(width: 44, height: 44)
                                    .background(Circle().fill(hue.face))
                                    .background(Circle().fill(hue.edge).offset(y: 3))
                                    .padding(.bottom, 3)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(surah.name).font(Look.font(18, .heavy)).foregroundStyle(Look.ink).lineLimit(1).minimumScaleFactor(0.7)
                                    Text(surah.title(Lang.app) + " · " + count(surah.verses.count, "verse", "verset"))
                                        .font(Look.font(14, .medium)).foregroundStyle(Look.ash).lineLimit(1).minimumScaleFactor(0.7)
                                }
                                Spacer(minLength: 6)
                                Text(surah.ar).font(Look.arabic(24)).foregroundStyle(Look.ink).lineLimit(1).accessibilityHidden(true)
                            }
                            .padding(.vertical, 9)
                            .padding(.horizontal, 8)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(selected == surah.id ? Look.skySoft : Color.clear))
                            .padding(.horizontal, -8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(Press())
                        Hairline()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
    }
}

struct SurahPage: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(Sound.self) private var sound
    var surah: Surah

    @Environment(\.screen) private var screen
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

    /// Le bandeau de la sourate, à sa couleur : le nombre de versets, le nom, le sens, le nom arabe, et le bouton pour
    /// l'écouter en entier.
    private var heading: some View {
        let hue = surahHue(surah.id)
        let ink: Color = hue == .grey ? Look.ink : .white
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(count(surah.verses.count, "verse", "verset"))
                        .font(Look.caps(13))
                        .textCase(.uppercase)
                        .tracking(0.9)
                        .foregroundStyle(ink.opacity(0.85))
                    Text(surah.name)
                        .font(Look.display(30))
                        .foregroundStyle(ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .accessibilityAddTraits(.isHeader)
                    Text(surah.title(Lang.app))
                        .font(Look.font(15, .bold))
                        .foregroundStyle(ink.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 6)
                Text(surah.ar)
                    .font(Look.arabic(34))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityHidden(true)
            }
            Button {
                if current == nil { play(from: 1, all: true) } else { stop() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: current == nil ? "play.fill" : "stop.fill").font(.system(size: 15, weight: .bold))
                    Text(current == nil ? tr("Listen to the surah", "Écouter la sourate") : tr("Stop", "Arrêter"))
                }
                .foregroundStyle(hue == .grey ? Look.sky : hue.edge)
            }
            .buttonStyle(Tile(glaze: .white, height: 50))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(hue.face))
        .background(shape.fill(hue.edge).offset(y: 6))
        .padding(.bottom, 6)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if !screen.wide {
                    IconTile(icon: "chevron.left", label: tr("Back", "Retour"), size: 46) {
                        stop()
                        nav.reading = nil
                    }
                }
                Spacer(minLength: 6)
                // Pendant l'écoute, la page suit le verset : de quoi arrêter reste toujours sous la main.
                if current != nil {
                    IconTile(icon: "stop.fill", label: tr("Stop", "Arrêter"), size: 46, glaze: .sky) { stop() }
                }
            }
            .besideCamera(20)
            .padding(.leading, 20)
            .padding(.top, 8)
            .padding(.bottom, 8)
            if offline {
                Label(tr("No connection: the recitation can't play right now.", "Pas de connexion : la récitation ne peut pas jouer pour l'instant."), systemImage: "wifi.slash")
                    .font(Look.font(13, .semibold)).foregroundStyle(Look.ink)
                    .padding(10).frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.coralSoft))
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        heading.padding(.top, 4)
                        if let opening = surah.basmala {
                            ArabicText(text: opening, size: 26, color: Look.ash).padding(.top, 12)
                        }
                        Hairline().padding(.top, surah.basmala == nil ? 16 : 6)
                        ForEach(surah.verses) { verse in
                            VerseLine(verse: verse, hue: surahHue(surah.id), playing: current == verse.n) {
                                if current == verse.n { stop() } else { play(from: verse.n, all: false) }
                            }
                            .id(verse.n)
                            Hairline()
                        }
                        Credits()
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                    .column(640)
                }
                .onChange(of: current) { _, n in
                    if let n { withAnimation { proxy.scrollTo(n, anchor: .center) } }
                }
            }
        }
        .backdrop()
        .onDisappear(perform: stop)
    }
}

/// Un verset à lire : son numéro sur un rond pâle à la couleur de la sourate, le texte arabe, la translittération, le
/// sens. Pas de carte : un filet le sépare du suivant. Celui qui se fait entendre se pose sur un fond d'or pâle. On
/// l'écoute en le touchant.
private struct VerseLine: View {
    var verse: Verse
    var hue: Hue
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
                    .font(Look.caps(13))
                    .foregroundStyle(playing ? Look.ink : (hue == .grey ? Look.ash : hue.edge))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(playing ? Look.gold : hue.soft))
                Spacer()
                Image(systemName: playing ? "speaker.wave.3.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(playing ? Look.goldDeep : Look.mute)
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
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(playing ? Look.goldSoft : Color.clear))
        // Le fond d'or déborde un peu dans la marge : le texte, lui, reste aligné sur la page.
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
