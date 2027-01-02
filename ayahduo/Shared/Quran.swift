import Foundation

// Le contenu : Al-Fatiha et les sourates courtes de Juz Amma, préparées par tools/content.py à partir de sources
// reconnues (voir SOURCES.md). Rien n'est généré ni réécrit par l'appli : le texte arabe, la translittération et les
// traductions viennent tels quels de leurs sources. Ce fichier ne dépend que de Foundation.

struct Verse: Codable, Equatable, Identifiable {
    /// Le numéro du verset dans la sourate.
    var n: Int
    /// Le texte arabe (Tanzil, à l'identique).
    var ar: String
    /// Le verset découpé en mots : les mêmes caractères, dans le même ordre. Un signe de pause reste avec son mot.
    var words: [String]
    /// La translittération, pour le parent qui ne lit pas l'arabe.
    var tl: String
    /// Le sens, en anglais et en français.
    var en: String
    var fr: String
    /// La note du traducteur français, quand sa traduction y renvoie par [1].
    var frNote: String?
    var id: Int { n }

    func meaning(_ lang: Lang) -> String { lang == .fr ? fr : en }
    func note(_ lang: Lang) -> String? { lang == .fr ? frNote : nil }
}

struct Surah: Codable, Equatable, Identifiable {
    /// Le numéro de la sourate dans le Coran.
    var id: Int
    /// Son nom en arabe, et en lettres latines.
    var ar: String
    var name: String
    /// Le sens du nom.
    var en: String
    var fr: String
    /// La basmala qui se lit avant la sourate. Al-Fatiha n'en a pas ici : elle est son premier verset.
    var basmala: String?
    var verses: [Verse]

    func title(_ lang: Lang) -> String { lang == .fr ? fr : en }
    var wordCount: Int { verses.reduce(0) { $0 + $1.words.count } }
}

struct Library: Codable, Equatable {
    /// L'édition et la version de la traduction française (QuranEnc demande de les citer).
    var frenchEdition: String
    var surahs: [Surah]

    func surah(_ id: Int) -> Surah? { surahs.first { $0.id == id } }

    func verses(_ portion: Portion) -> [Verse] {
        surah(portion.surah)?.verses.filter { $0.n >= portion.from && $0.n <= portion.to } ?? []
    }

    static func decode(_ data: Data) -> Library? { try? JSONDecoder().decode(Library.self, from: data) }
}

/// Les récitations. Elles ne sont pas dans l'appli : les conditions de Quran Foundation interdisent de les y inclure.
/// L'appli les écoute chez Quran Foundation, et n'en garde une copie que si le parent le demande (AyahDuo/Recitations.swift).
enum Recitation {
    /// Le récitant des versets : une récitation d'enseignement, lente et nette.
    static let reciter = "Mahmoud Khalil Al-Husary (Muallim)"
    static let provider = "Quran Foundation"

    /// Un verset entier.
    static func verse(_ surah: Int, _ verse: Int) -> String {
        "https://mirrors.quranicaudio.com/everyayah/Husary_Muallim_128kbps/\(pad(surah))\(pad(verse)).mp3"
    }

    /// Un mot seul (les mots se comptent à partir de 1).
    static func word(_ surah: Int, _ verse: Int, _ word: Int) -> String {
        "https://audio.qurancdn.com/wbw/\(pad(surah))_\(pad(verse))_\(pad(word)).mp3"
    }

    /// Le nom de la copie gardée sur l'appareil.
    static func verseFile(_ surah: Int, _ verse: Int) -> String { "v_\(pad(surah))_\(pad(verse)).mp3" }
    static func wordFile(_ surah: Int, _ verse: Int, _ word: Int) -> String { "w_\(pad(surah))_\(pad(verse))_\(pad(word)).mp3" }

    /// Tout ce qu'une portion fait entendre : ses versets, puis leurs mots. (adresse, nom de la copie)
    static func all(_ verses: [Verse], surah: Int) -> [(url: String, file: String)] {
        var out = verses.map { (url: verse(surah, $0.n), file: verseFile(surah, $0.n)) }
        for v in verses {
            for i in v.words.indices { out.append((url: word(surah, v.n, i + 1), file: wordFile(surah, v.n, i + 1))) }
        }
        return out
    }

    /// Une copie ne se garde pas plus d'une semaine sans être redemandée, sauf si le parent a choisi de les garder.
    static let cacheLife: TimeInterval = 7 * 86_400

    private static func pad(_ n: Int) -> String { n < 10 ? "00\(n)" : n < 100 ? "0\(n)" : "\(n)" }
}
