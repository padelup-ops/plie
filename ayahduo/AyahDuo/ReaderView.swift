import SwiftUI

// Lire et écouter librement : toutes les sourates de l'appli, leur texte, leur sens, leur récitation.
// Cet écran est toujours ouvert à tous : le texte du Coran n'est jamais payant.

struct ReaderView: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav

    var body: some View {
        if let id = nav.reading, let surah = store.surah(id) {
            SurahPage(surah: surah).id(id)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(tr("Read", "Lire")).font(Look.font(34, .heavy)).foregroundStyle(Look.ink)
                    Text(tr("Every surah here is free to read and to listen to, always.", "Chaque sourate se lit et s'écoute ici gratuitement, toujours."))
                        .font(Look.font(15, .medium)).foregroundStyle(Look.grey).padding(.bottom, 6)
                    ForEach(store.library.surahs) { surah in
                        Button {
                            Feel.press(0.4)
                            nav.reading = surah.id
                        } label: {
                            HStack(spacing: 14) {
                                Text("\(surah.id)")
                                    .font(Look.font(15, .heavy))
                                    .foregroundStyle(Look.tealDeep)
                                    .frame(width: 46, height: 46)
                                    .background(Circle().fill(Look.teal.opacity(0.14)))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(surah.name).font(Look.font(18, .bold)).foregroundStyle(Look.ink)
                                    Text(surah.title(Lang.app) + " · " + count(surah.verses.count, "verse", "verset"))
                                        .font(Look.font(14, .medium)).foregroundStyle(Look.grey).lineLimit(1).minimumScaleFactor(0.7)
                                }
                                Spacer(minLength: 6)
                                Text(surah.ar).font(Look.arabic(22)).foregroundStyle(Look.ink.opacity(0.85)).lineLimit(1).accessibilityHidden(true)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Look.card).shadow(color: Look.ink.opacity(0.04), radius: 6, y: 2))
                        }
                        .buttonStyle(Press())
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .paper()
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

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                RoundIcon(icon: "chevron.left", label: tr("Back", "Retour"), size: 46, color: Look.card, ink: Look.ink) {
                    stop()
                    nav.reading = nil
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(surah.name).font(Look.font(22, .heavy)).foregroundStyle(Look.ink).lineLimit(1).minimumScaleFactor(0.7)
                    Text(surah.title(Lang.app)).font(Look.font(14, .medium)).foregroundStyle(Look.grey).lineLimit(1)
                }
                Spacer(minLength: 6)
                RoundIcon(icon: current == nil ? "play.fill" : "stop.fill", label: current == nil ? tr("Listen to the surah", "Écouter la sourate") : tr("Stop", "Arrêter"),
                          size: 52, color: Look.teal, ink: .white) {
                    if current == nil { play(from: 1, all: true) } else { stop() }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            if offline {
                Label(tr("No connection: the recitation can't play right now.", "Pas de connexion : la récitation ne peut pas jouer pour l'instant."), systemImage: "wifi.slash")
                    .font(Look.font(13, .semibold)).foregroundStyle(Look.ink)
                    .padding(10).frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.ember.opacity(0.18)))
                    .padding(.horizontal, 18)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 12) {
                        ArabicText(text: surah.ar, size: 40).padding(.top, 4).accessibilityHidden(true)
                        if let opening = surah.basmala {
                            ArabicText(text: opening, size: 26, color: Look.grey)
                        }
                        ForEach(surah.verses) { verse in
                            VerseCard(verse: verse, playing: current == verse.n, compact: true) {
                                if current == verse.n { stop() } else { play(from: verse.n, all: false) }
                            }
                            .id(verse.n)
                        }
                        Credits()
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
                }
                .onChange(of: current) { _, n in
                    if let n { withAnimation { proxy.scrollTo(n, anchor: .center) } }
                }
            }
        }
        .paper()
        .onDisappear(perform: stop)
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
        .foregroundStyle(Look.faint)
        .multilineTextAlignment(.center)
        .padding(.top, 10)
    }
}
