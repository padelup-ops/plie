// SAVEGIF : le cœur sans interface. Liens X, modèle de données, plan des images, recherche, fusion iCloud.
// Ce fichier n'utilise que Foundation : il se teste aussi hors d'un iPhone (savegif/tools/coretest).
import Foundation

// MARK: - Langue

/// Texte en français si le téléphone est en français, sinon en anglais.
func tr(_ en: String, _ fr: String) -> String { AppLanguage.isFrench ? fr : en }

enum AppLanguage {
    static let isFrench: Bool = (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("fr")
}

// MARK: - Travail hors de l'écran

private final class WorkBox<T>: @unchecked Sendable {
    let work: () throws -> T
    var result: Result<T, Error>?
    init(_ work: @escaping () throws -> T) { self.work = work }
}

/// Fait le travail lourd hors de l'écran, et le prévient si la tâche qui l'attend est annulée
/// (le travail regarde `Task.isCancelled`).
func offMain<T>(_ work: @escaping () throws -> T) async throws -> T {
    let box = WorkBox(work)
    let task = Task.detached(priority: .userInitiated) {
        box.result = Result { try box.work() }
    }
    await withTaskCancellationHandler {
        await task.value
    } onCancel: {
        task.cancel()
    }
    guard let result = box.result else { throw CancellationError() }
    return try result.get()
}

// MARK: - Liens X

enum XLink {
    /// Premier lien d'un texte collé, sans la ponctuation de fin.
    static func clean(_ text: String) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var s = t
        if let r = t.range(of: #"https?://\S+"#, options: .regularExpression) { s = String(t[r]) }
        while let last = s.last, ")].,;".contains(last) { s.removeLast() }
        return s
    }

    /// Identifiant du post : « …/status/123 », ou un identifiant seul.
    static func postID(in text: String) -> String? {
        if let r = text.range(of: #"status(es)?/\d+"#, options: .regularExpression) {
            let part = text[r]
            if let slash = part.lastIndex(of: "/") { return String(part[part.index(after: slash)...]) }
        }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count >= 10, t.allSatisfy({ $0.isASCII && $0.isNumber }) { return t }
        return nil
    }

    /// Lien court t.co : il faut le suivre pour trouver le post.
    static func isShortLink(_ text: String) -> Bool {
        text.range(of: #"^(https?://)?(www\.)?t\.co/\w+"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func looksValid(_ text: String) -> Bool {
        let link = clean(text)
        return postID(in: link) != nil || isShortLink(link)
    }
}

/// Jeton demandé par l'adresse d'intégration de X : l'identifiant du post, converti comme le fait JavaScript
/// avec `((id / 1e15) * Math.PI).toString(36)`, sans les zéros ni le point.
enum XToken {
    static func token(for id: String) -> String {
        guard let n = Double(id), n.isFinite, n > 0 else { return "0" }
        let text = radix36((n / 1e15) * Double.pi)
        return String(text.filter { $0 != "0" && $0 != "." })
    }

    /// Même résultat que `Number.prototype.toString(36)` de V8 pour un nombre positif.
    static func radix36(_ value: Double) -> String {
        let chars = Array("0123456789abcdefghijklmnopqrstuvwxyz")
        let radix = 36.0
        var integer = value.rounded(.down)
        var fraction = value - integer
        var delta = 0.5 * (value.nextUp - value)
        delta = max(Double.leastNonzeroMagnitude, delta)
        var frac: [Character] = []
        if fraction >= delta {
            repeat {
                fraction *= radix
                delta *= radix
                let digit = Int(fraction)
                frac.append(chars[digit])
                fraction -= Double(digit)
                if fraction > 0.5 || (fraction == 0.5 && digit % 2 == 1) {
                    if fraction + delta > 1 {
                        // Arrondi vers le haut, avec retenue.
                        while true {
                            guard let c = frac.popLast() else { integer += 1; break }
                            let d = chars.firstIndex(of: c) ?? 0
                            if d + 1 < 36 { frac.append(chars[d + 1]); break }
                        }
                        break
                    }
                }
            } while fraction >= delta
        }
        var digits: [Character] = []
        var i = integer
        repeat {
            let r = i.truncatingRemainder(dividingBy: radix)
            digits.append(chars[Int(r)])
            i = (i - r) / radix
        } while i > 0
        return String(digits.reversed()) + (frac.isEmpty ? "" : "." + String(frac))
    }
}

// MARK: - Post X

struct XVideo: Codable, Hashable {
    var url: String
    var thumb: String
    var width: Int
    var height: Int
    var duration: Double
    var isGIF: Bool
}

struct XPost: Codable, Hashable {
    var id: String
    var url: String
    var author: String
    var text: String
    var videos: [XVideo]
    /// Le service qui a répondu (affiché dans l'auto-test).
    var source: String
}

enum XError: Error, LocalizedError, Equatable {
    case badLink
    case notFound
    case noMedia
    case network(String)

    var errorDescription: String? {
        switch self {
        case .badLink:
            return tr("That is not an X post link. Copy the link from a post on X.",
                      "Ce n'est pas un lien de post X. Copie le lien depuis un post sur X.")
        case .notFound:
            return tr("Could not load that post. It may be private or deleted.",
                      "Impossible de charger ce post. Il est peut-être privé ou supprimé.")
        case .noMedia:
            return tr("No GIF or video in that post.", "Pas de GIF ni de vidéo dans ce post.")
        case .network:
            return tr("No connection. Check your network and try again.",
                      "Pas de connexion. Vérifie ton réseau et réessaie.")
        }
    }
}

// MARK: - Bibliothèque

struct LibraryItem: Codable, Identifiable, Hashable {
    /// « identifiant du post - rang de la vidéo dans le post ».
    var id: String
    var postURL: String
    var author: String
    var text: String
    /// Adresse de la vidéo chez X : sert à la retélécharger sur un autre appareil.
    var videoURL: String
    var width: Int
    var height: Int
    var duration: Double
    var createdAt: Date
    var tags: [String] = []
    var ocr: String = ""
    var collections: [String] = []
    var favorite: Bool = false
    var analyzed: Bool = false
}

// MARK: - Montage

enum CropPreset: String, Codable, CaseIterable {
    case original, square, portrait, landscape, story

    /// Largeur divisée par hauteur, ou nil pour garder le cadre d'origine.
    var ratio: Double? {
        switch self {
        case .original: return nil
        case .square: return 1
        case .portrait: return 4.0 / 5.0
        case .landscape: return 16.0 / 9.0
        case .story: return 9.0 / 16.0
        }
    }

    var label: String {
        switch self {
        case .original: return tr("Original", "Original")
        case .square: return "1:1"
        case .portrait: return "4:5"
        case .landscape: return "16:9"
        case .story: return "9:16"
        }
    }
}

enum LoopMode: String, Codable, CaseIterable {
    case forward, reverse, boomerang

    var label: String {
        switch self {
        case .forward: return tr("Normal", "Normal")
        case .reverse: return tr("Reverse", "Inversé")
        case .boomerang: return "Boomerang"
        }
    }
}

struct EditSettings: Codable, Equatable {
    var start: Double = 0
    /// 0 = jusqu'à la fin de la vidéo.
    var end: Double = 0
    var crop: CropPreset = .original
    var speed: Double = 1
    var loop: LoopMode = .forward
    var caption: String = ""
    var captionTop: Bool = false

    var isUntouched: Bool { self == EditSettings() }
}

struct PixelRect: Equatable {
    var x: Int
    var y: Int
    var w: Int
    var h: Int
}

enum Geometry {
    /// Zone gardée par le recadrage, centrée, en pixels de la vidéo (origine en haut à gauche).
    static func cropRect(width: Int, height: Int, crop: CropPreset) -> PixelRect {
        guard let ratio = crop.ratio, width > 0, height > 0 else { return PixelRect(x: 0, y: 0, w: max(width, 1), h: max(height, 1)) }
        let current = Double(width) / Double(height)
        if current > ratio {
            let w = max(2, Int((Double(height) * ratio).rounded()))
            return PixelRect(x: (width - w) / 2, y: 0, w: min(w, width), h: height)
        }
        let h = max(2, Int((Double(width) / ratio).rounded()))
        return PixelRect(x: 0, y: (height - h) / 2, w: width, h: min(h, height))
    }

    /// Taille de sortie : jamais agrandie, largeur plafonnée, hauteur plafonnée à 1080, dimensions paires.
    static func outputSize(width: Int, height: Int, maxWidth: Int, maxHeight: Int = 1080) -> (w: Int, h: Int) {
        let scale = min(1, Double(maxWidth) / Double(max(width, 1)), Double(maxHeight) / Double(max(height, 1)))
        let w = max(2, Int((Double(width) * scale / 2).rounded()) * 2)
        let h = max(2, Int((Double(height) * scale / 2).rounded()) * 2)
        return (w, h)
    }

    /// Place une image dans un carré sans la déformer (pour les stickers).
    static func fit(width: Int, height: Int, inSquare side: Int) -> PixelRect {
        let scale = min(Double(side) / Double(max(width, 1)), Double(side) / Double(max(height, 1)))
        let w = max(1, Int((Double(width) * scale).rounded()))
        let h = max(1, Int((Double(height) * scale).rounded()))
        return PixelRect(x: (side - w) / 2, y: (side - h) / 2, w: w, h: h)
    }
}

/// Quelles images lire dans la vidéo, et dans quel ordre les jouer.
struct FramePlan: Equatable {
    /// Instants à lire dans la vidéo, croissants.
    var sourceTimes: [Double]
    /// Ordre de lecture : rangs dans `sourceTimes`.
    var order: [Int]
    /// Durée d'affichage de chaque image, en secondes.
    var delay: Double

    var duration: Double { Double(order.count) * delay }

    /// Un GIF ne dépasse pas 15 secondes, comme sur le site.
    static let maxSeconds = 15.0

    /// Fluidité choisie comme sur le site : plus le GIF est long, moins il y a d'images par seconde.
    static func fps(forDuration d: Double, maxWidth: Int) -> Int {
        var f = d <= 6 ? 15 : (d <= 10 ? 12 : 10)
        if maxWidth <= 480 { f = min(f, 12) }
        return f
    }

    static func range(duration: Double, edit: EditSettings) -> (start: Double, end: Double) {
        let total = max(duration, 0.05)
        let start = min(max(edit.start, 0), max(0, total - 0.05))
        let end = edit.end > start ? min(edit.end, total) : total
        return (start, end)
    }

    static func make(duration: Double, edit: EditSettings, fps: Int? = nil, maxWidth: Int = 720,
                     maxSeconds: Double = FramePlan.maxSeconds) -> FramePlan {
        let (start, end) = range(duration: duration, edit: edit)
        let speed = min(max(edit.speed, 0.25), 4)
        // Un boomerang joue l'aller puis le retour : l'aller ne prend que la moitié du temps permis.
        let limit = edit.loop == .boomerang ? maxSeconds / 2 : maxSeconds
        let played = min((end - start) / speed, limit)
        let rate = fps ?? FramePlan.fps(forDuration: edit.loop == .boomerang ? played * 2 : played, maxWidth: maxWidth)
        let count = max(1, Int((played * Double(rate)).rounded(.down)))
        let step = speed / Double(rate)
        let last = max(0, duration - 0.05)
        let times = (0..<count).map { min(start + Double($0) * step, last) }
        var order = Array(0..<count)
        switch edit.loop {
        case .forward: break
        case .reverse: order.reverse()
        case .boomerang: if count > 2 { order += Array((1..<(count - 1)).reversed()) }
        }
        return FramePlan(sourceTimes: times, order: order, delay: 1.0 / Double(rate))
    }
}

// MARK: - Export

struct SizeTarget: Identifiable, Equatable {
    var id: String
    var label: String
    /// 0 = sans limite.
    var bytes: Int

    static let all: [SizeTarget] = [
        SizeTarget(id: "none", label: tr("No limit", "Sans limite"), bytes: 0),
        SizeTarget(id: "discord", label: "Discord · 10 MB", bytes: 9_800_000),
        SizeTarget(id: "x", label: "X · 15 MB", bytes: 14_700_000),
        SizeTarget(id: "whatsapp", label: "WhatsApp · 16 MB", bytes: 15_600_000),
        SizeTarget(id: "light", label: tr("Light · 2 MB", "Léger · 2 MB"), bytes: 1_950_000),
    ]
}

struct ExportOptions: Codable, Equatable {
    enum Format: String, Codable { case gif, mp4 }
    var format: Format = .gif
    /// 480 ou 720, comme sur le site.
    var width: Int = 720
    /// Identifiant d'une `SizeTarget`.
    var target: String = "none"

    var budget: Int { SizeTarget.all.first { $0.id == target }?.bytes ?? 0 }
}

enum SizeFit {
    /// Largeur à essayer ensuite pour passer sous la limite, d'après la taille obtenue.
    /// Le poids d'un GIF suit à peu près sa surface : on réduit la largeur de la racine du rapport.
    static func nextWidth(current: Int, bytes: Int, budget: Int, minimum: Int = 120) -> Int {
        guard budget > 0, bytes > budget else { return current }
        let ratio = (Double(budget) / Double(bytes)).squareRoot() * 0.93
        let w = Int((Double(current) * ratio / 2).rounded(.down)) * 2
        return max(minimum, min(w, current - 2))
    }

    /// Fluidité à essayer ensuite quand il faut beaucoup réduire.
    static func nextFPS(current: Int, bytes: Int, budget: Int) -> Int {
        guard budget > 0, Double(bytes) > Double(budget) * 2 else { return current }
        for candidate in [12, 10, 8] where candidate < current { return candidate }
        return current
    }
}

func sizeText(_ bytes: Int) -> String {
    if bytes >= 1_048_576 { return String(format: "%.1f MB", Double(bytes) / 1_048_576) }
    return "\(max(1, Int((Double(bytes) / 1024).rounded()))) KB"
}

// MARK: - Recherche

enum Search {
    static func normalize(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
    }

    /// Les étiquettes trouvées par l'iPhone sont en anglais : on cherche aussi avec leur mot français.
    static let french: [String: String] = [
        "cat": "chat", "dog": "chien", "people": "personnes", "person": "personne", "adult": "adulte",
        "baby": "bébé", "child": "enfant", "animal": "animal", "bird": "oiseau", "fish": "poisson",
        "horse": "cheval", "food": "nourriture", "drink": "boisson", "car": "voiture", "vehicle": "véhicule",
        "sport": "sport", "sports": "sport", "ball": "ballon", "soccer": "football", "basketball": "basket",
        "dance": "danse", "dancing": "danse", "music": "musique", "concert": "concert", "text": "texte",
        "document": "document", "screenshot": "capture", "cartoon": "dessin animé", "illustrations": "illustration",
        "outdoor": "extérieur", "indoor": "intérieur", "sky": "ciel", "water": "eau", "sea": "mer",
        "beach": "plage", "snow": "neige", "night_sky": "nuit", "fire": "feu", "flower": "fleur",
        "tree": "arbre", "mountain": "montagne", "city": "ville", "building": "bâtiment", "street": "rue",
        "computer": "ordinateur", "phone": "téléphone", "game": "jeu", "toy": "jouet", "money": "argent",
        "clothing": "vêtement", "face": "visage", "hand": "main", "smile": "sourire", "crowd": "foule",
        "feline": "félin", "canine": "chien", "kitten": "chaton", "puppy": "chiot", "mammal": "mammifère",
    ]

    static func words(for item: LibraryItem) -> String {
        var parts = [item.text, item.author, item.ocr]
        parts += item.collections
        for tag in item.tags {
            parts.append(tag.replacingOccurrences(of: "_", with: " "))
            if let fr = french[tag] { parts.append(fr) }
        }
        return normalize(parts.joined(separator: " "))
    }

    static func matches(_ item: LibraryItem, query: String) -> Bool {
        let terms = normalize(query).split(separator: " ")
        if terms.isEmpty { return true }
        let hay = words(for: item)
        return terms.allSatisfy { hay.contains($0) }
    }

    /// Étiquette à afficher, dans la langue du téléphone.
    static func display(_ tag: String) -> String {
        if AppLanguage.isFrench, let fr = french[tag] { return fr }
        return tag.replacingOccurrences(of: "_", with: " ")
    }
}

// MARK: - Synchro iCloud

/// Ce qui voyage par iCloud : la fiche d'un GIF, sans la vidéo (chaque appareil la retélécharge chez X).
struct SyncRecord: Codable, Hashable {
    var id: String
    var postURL: String
    var videoURL: String
    var author: String
    var text: String
    var width: Int
    var height: Int
    var duration: Double
    var createdAt: Date
    var collections: [String]
    var favorite: Bool
    var tags: [String]
}

struct SyncState: Codable, Equatable {
    var items: [SyncRecord] = []
    var deleted: [String] = []
}

enum Sync {
    static func record(from item: LibraryItem) -> SyncRecord {
        SyncRecord(id: item.id, postURL: item.postURL, videoURL: item.videoURL, author: item.author,
                   text: String(item.text.prefix(140)), width: item.width, height: item.height,
                   duration: item.duration, createdAt: item.createdAt, collections: item.collections,
                   favorite: item.favorite, tags: Array(item.tags.prefix(8)))
    }

    static func item(from r: SyncRecord) -> LibraryItem {
        LibraryItem(id: r.id, postURL: r.postURL, author: r.author, text: r.text, videoURL: r.videoURL,
                    width: r.width, height: r.height, duration: r.duration, createdAt: r.createdAt,
                    tags: r.tags, ocr: "", collections: r.collections, favorite: r.favorite, analyzed: !r.tags.isEmpty)
    }

    /// Fusionne la bibliothèque de l'appareil et celle d'iCloud.
    /// Une suppression gagne toujours ; pour un GIF présent des deux côtés, l'appareil garde ses réglages.
    static func merge(local: [LibraryItem], localDeleted: [String], remote: SyncState)
        -> (state: SyncState, toAdd: [SyncRecord], toRemove: [String]) {
        var deleted: [String] = []
        var seen = Set<String>()
        for id in localDeleted + remote.deleted where seen.insert(id).inserted { deleted.append(id) }
        if deleted.count > 2000 { deleted = Array(deleted.suffix(2000)) }
        let gone = Set(deleted)
        let localIDs = Set(local.map(\.id))
        let toRemove = local.map(\.id).filter { gone.contains($0) }
        let toAdd = remote.items.filter { !localIDs.contains($0.id) && !gone.contains($0.id) }
        var items = local.filter { !gone.contains($0.id) }.map(record(from:)) + toAdd
        items.sort { $0.createdAt > $1.createdAt }
        return (SyncState(items: items, deleted: deleted), toAdd, toRemove)
    }

    /// iCloud limite ce stockage à 1 Mo : au-delà, les fiches les plus anciennes ne voyagent pas.
    static func encode(_ state: SyncState, maxBytes: Int = 900_000) -> Data {
        var s = state
        let encoder = JSONEncoder()
        // Clés triées : le même état donne toujours les mêmes octets (pas d'envoi inutile).
        encoder.outputFormatting = .sortedKeys
        var data = (try? encoder.encode(s)) ?? Data()
        while data.count > maxBytes, s.items.count > 1 {
            s.items.removeLast(max(1, s.items.count / 10))
            data = (try? encoder.encode(s)) ?? Data()
        }
        return data
    }

    static func decode(_ data: Data?) -> SyncState {
        guard let data, let s = try? JSONDecoder().decode(SyncState.self, from: data) else { return SyncState() }
        return s
    }
}
