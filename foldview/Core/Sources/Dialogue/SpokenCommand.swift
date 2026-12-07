import Foundation

/// Ce que l'assistant comprend tout seul, sans modèle de langage : les demandes simples, dites en français ou en
/// anglais. Tout le reste (la conversation) part au modèle, quand l'appareil en a un.
public enum SpokenCommand: Equatable, Sendable {
    /// « Quelle heure est-il ? »
    case time
    /// « On est quel jour ? »
    case date
    /// « Minuteur dix minutes ». `nil` : la durée déjà réglée dans l'app.
    case startTimer(seconds: Int?)
    case stopTimer
    case pauseTimer
    case resumeTimer
    /// « Il reste combien sur le minuteur ? »
    case timerStatus
    /// « Arrête la sonnerie. »
    case stopRinging
    case startFocus
    case stopFocus
    /// « Bonne nuit. »
    case nightOn
    case nightOff
    case greeting
    case thanks
    /// « Qui es-tu ? »
    case identity
    /// « Que sais-tu faire ? »
    case help
    /// « Stop », « tais-toi », « laisse tomber ».
    case dismiss
}

public enum SpokenParser {
    // MARK: Les mots

    /// Le texte en mots simples : minuscules, sans accents, sans ponctuation, les chiffres séparés des lettres
    /// (« 1h30 » donne « 1 », « h », « 30 »).
    public static func words(_ text: String) -> [String] {
        let plain: String = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .lowercased()
        var result: [String] = []
        var current = ""
        var digits = false
        func flush() {
            if !current.isEmpty { result.append(current) }
            current = ""
        }
        for scalar in plain.unicodeScalars {
            let isDigit: Bool = scalar.value >= 48 && scalar.value <= 57
            let isLetter: Bool = scalar.value >= 97 && scalar.value <= 122
            guard isDigit || isLetter else {
                flush()
                continue
            }
            if !current.isEmpty, digits != isDigit { flush() }
            digits = isDigit
            current.unicodeScalars.append(scalar)
        }
        flush()
        return result
    }

    private static let small: [String: Int] = [
        "zero": 0, "un": 1, "une": 1, "deux": 2, "trois": 3, "quatre": 4, "cinq": 5, "six": 6, "sept": 7, "huit": 8,
        "neuf": 9, "dix": 10, "onze": 11, "douze": 12, "treize": 13, "quatorze": 14, "quinze": 15, "seize": 16,
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
        "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17,
        "eighteen": 18, "nineteen": 19,
    ]

    private static let tens: [String: Int] = [
        "vingt": 20, "vingts": 20, "trente": 30, "quarante": 40, "cinquante": 50, "soixante": 60,
        "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90,
    ]

    /// Le nombre écrit à partir du mot `start`, en chiffres ou en lettres (jusqu'à 99), et combien de mots il occupe.
    static func number(_ words: [String], at start: Int) -> (value: Int, length: Int)? {
        guard start < words.count else { return nil }
        let word: String = words[start]
        if let value = Int(word), word.count <= 4 { return (value, 1) }
        func at(_ i: Int) -> String? { i < words.count ? words[i] : nil }
        func unit(_ i: Int, upTo limit: Int) -> Int? {
            guard let next = at(i), let value = small[next], value >= 1, value <= limit else { return nil }
            return value
        }
        // « quatre-vingt », « quatre-vingt-dix-sept »
        if word == "quatre", let next = at(start + 1), next == "vingt" || next == "vingts" {
            if let more = unit(start + 2, upTo: 16) {
                if more == 10, let last = unit(start + 3, upTo: 9), last >= 7 { return (90 + last, 4) }
                return (80 + more, 3)
            }
            return (80, 2)
        }
        if let ten = tens[word] {
            // « vingt et un », « soixante et onze »
            if at(start + 1) == "et", let more = unit(start + 2, upTo: ten == 60 ? 11 : 1), more == 1 || more == 11 {
                return (ten + more, 3)
            }
            if let more = unit(start + 1, upTo: ten == 60 ? 16 : 9) {
                // « soixante-dix-sept »
                if ten == 60, more == 10, let last = unit(start + 2, upTo: 9), last >= 7 { return (70 + last, 3) }
                return (ten + more, 2)
            }
            return (ten, 1)
        }
        if let value = small[word] {
            // « dix-sept », « dix-huit », « dix-neuf »
            if value == 10, let last = unit(start + 1, upTo: 9), last >= 7 { return (10 + last, 2) }
            return (value, 1)
        }
        return nil
    }

    private static func unitSeconds(_ word: String?) -> Int? {
        switch word {
        case "heure", "heures", "h", "hour", "hours", "hr", "hrs": return 3600
        case "minute", "minutes", "min", "mins", "mn": return 60
        case "seconde", "secondes", "second", "seconds", "sec", "secs", "s": return 1
        default: return nil
        }
    }

    // MARK: Les durées

    /// La durée dite dans la phrase, en secondes : « dix minutes », « 1h30 », « une heure et demie », « un quart
    /// d'heure », « 2 minutes 30 ». `nil` : aucune.
    public static func duration(in words: [String]) -> Int? {
        var total = 0
        var found = false
        /// L'unité du dernier morceau lu : un nombre nu qui la suit compte dans l'unité d'en dessous (« 1 heure 30 »).
        var last: Int?
        var i = 0
        func at(_ index: Int) -> String? { index < words.count ? words[index] : nil }
        /// « quart d'heure », « quarter of an hour » à partir de `index` : combien de mots.
        func quarter(_ index: Int) -> Int? {
            guard let word = at(index) else { return nil }
            if word == "quart" || word == "quarts" {
                if at(index + 1) == "d", at(index + 2) == "heure" { return 3 }
                if at(index + 1) == "heure" { return 2 }
            }
            if word == "quarter" || word == "quarters" {
                var j = index + 1
                if at(j) == "of" { j += 1 }
                if at(j) == "an" || at(j) == "a" { j += 1 }
                if at(j) == "hour" { return j + 1 - index }
            }
            return nil
        }
        /// « demi-heure », « half an hour » à partir de `index`.
        func half(_ index: Int) -> Int? {
            guard let word = at(index) else { return nil }
            if word == "demi" || word == "demie", at(index + 1) == "heure" { return 2 }
            if word == "half" {
                var j = index + 1
                if at(j) == "an" || at(j) == "a" { j += 1 }
                if at(j) == "hour" { return j + 1 - index }
            }
            return nil
        }
        while i < words.count {
            if let length = half(i) {
                total += 1800
                found = true
                last = 60
                i += length
                continue
            }
            if let length = quarter(i) {
                total += 900
                found = true
                last = 60
                i += length
                continue
            }
            // « an hour », « a minute »
            if words[i] == "a" || words[i] == "an", let seconds = unitSeconds(at(i + 1)), seconds >= 60 {
                total += seconds
                found = true
                last = seconds
                i += 2
                if at(i) == "and", at(i + 1) == "a", at(i + 2) == "half" {
                    total += seconds / 2
                    i += 3
                }
                continue
            }
            guard let (value, length) = number(words, at: i) else {
                i += 1
                continue
            }
            let next: Int = i + length
            if let count = quarter(next) {
                // « trois quarts d'heure »
                total += value * 900
                found = true
                last = 60
                i = next + count
                continue
            }
            if let seconds = unitSeconds(at(next)) {
                total += value * seconds
                found = true
                last = seconds
                i = next + 1
                // « une heure et demie », « an hour and a half »
                if at(i) == "et", at(i + 1) == "demi" || at(i + 1) == "demie" {
                    total += seconds / 2
                    i += 2
                } else if at(i) == "and", at(i + 1) == "a", at(i + 2) == "half" {
                    total += seconds / 2
                    i += 3
                }
                continue
            }
            if let unit = last, unit > 1, value < 60 {
                // Un nombre nu après des heures : des minutes ; après des minutes : des secondes.
                total += value * (unit == 3600 ? 60 : 1)
                last = unit == 3600 ? 60 : 1
            }
            i = next
        }
        return found && total > 0 ? total : nil
    }

    // MARK: Les demandes

    /// La demande simple que contient la phrase, ou `nil` si c'est autre chose (de la conversation).
    public static func command(in text: String) -> SpokenCommand? {
        let all: [String] = words(text)
        guard !all.isEmpty else { return nil }
        let padded: String = " " + all.joined(separator: " ") + " "
        func has(_ phrases: String...) -> Bool {
            for phrase in phrases where padded.contains(" " + phrase + " ") { return true }
            return false
        }
        let length: Int? = duration(in: all)
        let stop: Bool = has("arrete", "arreter", "arretes", "arretez", "stop", "stoppe", "annule", "annuler", "coupe", "couper",
                             "supprime", "enleve", "termine", "terminer", "eteins", "eteindre", "desactive", "cancel", "end",
                             "turn off", "switch off", "quit", "disable")
        let asks: Bool = has("c est quoi", "qu est ce que", "qu est ce qu", "explique", "what is", "what s", "explain", "pourquoi", "why")

        // La sonnerie
        if stop, has("sonnerie", "alarme", "alarm", "ringing", "reveil", "ca sonne") { return .stopRinging }

        // Le minuteur
        let timer: Bool = has("minuteur", "minuterie", "timer", "chrono", "chronometre", "compte a rebours", "countdown")
        let remind: Bool = has("previens moi dans", "reveille moi dans", "rappelle moi dans", "dis le moi dans", "sonne dans",
                               "remind me in", "wake me in", "tell me in", "alert me in", "ring in")
        if (timer && !asks) || (remind && length != nil) {
            if length == nil {
                if has("combien", "reste", "restant", "remaining", "left", "how long", "how much", "ou en est") { return .timerStatus }
                if stop { return .stopTimer }
                if has("pause", "suspends") { return .pauseTimer }
                if has("reprends", "reprendre", "relance", "resume", "continue") { return .resumeTimer }
            }
            return .startTimer(seconds: length)
        }
        // Une durée toute seule : « dix minutes ».
        if let length, all.count <= 4, !has("dans", "il y a", "depuis", "ago", "in") { return .startTimer(seconds: length) }

        // La concentration
        if has("concentration", "focus", "pomodoro", "seance de travail", "session de travail", "work session", "me concentrer"), !asks {
            return stop ? .stopFocus : .startFocus
        }

        // La nuit
        if has("bonne nuit", "good night", "goodnight") { return .nightOn }
        if has("mode nuit", "night mode", "veilleuse", "nightlight"), !asks { return stop ? .nightOff : .nightOn }

        // L'heure, le jour
        if has("quelle heure", "heure est il", "heure qu il est", "donne moi l heure", "dis moi l heure", "tu as l heure",
               "l heure s il te plait", "what time", "time is it", "tell me the time", "got the time") { return .time }
        if has("quel jour", "quelle date", "le combien", "date d aujourd hui", "date du jour", "what day", "what date",
               "today s date", "what s the date", "what is the date") { return .date }

        // La politesse
        if has("qui es tu", "t es qui", "tu es qui", "comment tu t appelles", "comment t appelles tu", "c est quoi ton nom",
               "quel est ton nom", "who are you", "what s your name", "what is your name", "what are you") { return .identity }
        if has("que sais tu faire", "tu sais faire quoi", "qu est ce que tu sais faire", "tu peux faire quoi", "que peux tu faire",
               "a quoi tu sers", "what can you do", "what do you do") { return .help }
        if all.count <= 3, has("stop", "tais toi", "silence", "chut", "arrete", "annule", "laisse tomber", "rien", "never mind",
                               "nevermind", "shut up", "quiet", "nothing", "cancel") { return .dismiss }
        if all.count <= 4, has("merci", "thanks", "thank you", "thank") { return .thanks }
        if all.count <= 4, ["bonjour", "salut", "coucou", "hello", "hi", "hey", "bonsoir", "yo"].contains(all[0]) { return .greeting }
        return nil
    }

    // MARK: Dire une durée

    /// Une durée à dire à voix haute : « 10 minutes », « 1 heure 30 », « 2 minutes et 5 secondes ».
    public static func phrase(seconds total: Int, french: Bool) -> String {
        let all: Int = max(0, total)
        let hours: Int = all / 3600
        let minutes: Int = (all % 3600) / 60
        let seconds: Int = all % 60
        func count(_ value: Int, _ fr: String, _ en: String) -> String {
            let name: String = french ? fr : en
            return "\(value) \(name)" + (value > 1 ? "s" : "")
        }
        var parts: [String] = []
        if hours > 0 { parts.append(count(hours, "heure", "hour")) }
        if minutes > 0 { parts.append(count(minutes, "minute", "minute")) }
        if seconds > 0 || parts.isEmpty { parts.append(count(seconds, "seconde", "second")) }
        if parts.count == 1 { return parts[0] }
        let lastPart: String = parts.removeLast()
        return parts.joined(separator: " ") + (french ? " et " : " and ") + lastPart
    }
}
