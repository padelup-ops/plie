import Foundation

// CrashNote.swift — Foldboard
//
// Le carnet des dernières étapes du clavier, pour comprendre un clavier qui « saute » (par exemple après la touche
// globe sur l'écran déplié) : quelques repères écrits directement dans un fichier, un par étape, et, si le clavier
// plante, le genre de plantage et la pile d'appels. Au redémarrage suivant, le relevé de diagnostic (appui long sur
// « masquer le clavier ») montre la fin du carnet d'avant. Aucun texte tapé, rien ne quitte l'iPhone tout seul.
//
// Un fichier et non les préférences : une écriture dans les préférences n'est pas garantie si le clavier est tué
// dans la seconde, alors qu'une ligne écrite dans un fichier lui survit.

/// Le fichier ouvert du carnet, et la place pour la pile d'appels : globaux, parce qu'un gestionnaire de signal ne
/// peut rien capturer ni allouer.
private var kbCrashFD: Int32 = -1
private var kbCrashFrames: UnsafeMutablePointer<UnsafeMutableRawPointer?>?

/// Le clavier plante (accès mémoire, piège de Swift, abandon) : on note le signal et la pile, puis on laisse iOS
/// faire son rapport comme d'habitude.
private func kbCrashSignal(_ sig: Int32) {
    let fd = kbCrashFD
    if fd >= 0 {
        // « signal NN\n », sans allocation.
        var line: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8) =
            (115, 105, 103, 110, 97, 108, 32, UInt8(48 + (sig / 10) % 10), UInt8(48 + sig % 10), 10)
        withUnsafeBytes(of: &line) { _ = write(fd, $0.baseAddress, 10) }
        if let frames = kbCrashFrames {
            let n = backtrace(frames, 40)
            backtrace_symbols_fd(frames, n, fd)
        }
    }
    signal(sig, SIG_DFL)
    raise(sig)
}

enum KBCrashNote {
    /// La fin du carnet de la fois d'avant (le clavier a redémarré depuis) : vide si rien à signaler.
    private(set) static var previous = ""
    /// Le clavier d'avant a planté : « previous » tient alors les derniers repères, le signal et le haut de la pile.
    private(set) static var previousCrashed = false
    private static var installed = false
    private static var written = 0
    private static let clock: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "dd/MM HH:mm:ss.SSS"
        return f
    }()

    private static var path: String {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.path ?? NSTemporaryDirectory()
        return (dir as NSString).appendingPathComponent("foldboard-etapes.txt")
    }

    /// Une fois par démarrage du clavier : on garde la fin du carnet précédent, puis on repart d'un carnet vide.
    static func install() {
        guard !installed else { return }
        installed = true
        if let data = FileManager.default.contents(atPath: path), !data.isEmpty {
            let text = String(decoding: data.suffix(14_000), as: UTF8.self)
            let lines: [String] = text.split(separator: "\n").map { String($0.prefix(230)) }
            if let crash = crashExcerpt(lines) {
                previousCrashed = true
                previous = crash
            } else {
                previous = lines.suffix(30).joined(separator: "\n")
            }
        }
        noteStart()
        kbCrashFD = open(path, O_WRONLY | O_CREAT | O_TRUNC | O_APPEND, 0o600)
        kbCrashFrames = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: 40)
        kbCrashFrames?.initialize(repeating: nil, count: 40)
        NSSetUncaughtExceptionHandler { e in
            KBCrashNote.step("exception \(e.name.rawValue) : \(e.reason ?? "")")
            KBCrashNote.step(e.callStackSymbols.prefix(16).joined(separator: "\n"))
        }
        for sig in [SIGTRAP, SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGFPE] { signal(sig, kbCrashSignal) }
        step("démarrage")
    }

    /// Le carnet finit-il sur un plantage ? Alors les derniers repères, le signal et le haut de la pile : la cause
    /// est en haut. (Le rapport du 20/12 n'en montrait que le bas, les douze dernières lignes : impossible d'y lire
    /// où le clavier avait planté.)
    static func crashExcerpt(_ lines: [String]) -> String? {
        guard let at = lines.lastIndex(where: { $0.hasPrefix("signal ") }) else { return nil }
        var from: Int = max(0, at - 5)
        var to: Int = min(lines.count, at + 27)
        if let e = lines[..<at].lastIndex(where: { $0.contains(" exception ") }), at - e < 24 {
            // Une exception : son nom, sa pile (notée avant le signal), puis le début de celle du signal.
            from = max(0, e - 3)
            to = min(lines.count, at + 7)
        }
        return lines[from..<to].map { compact($0) }.joined(separator: "\n")
    }

    /// Banc d'essai : un carnet qui finit sur un plantage rend bien le signal et le haut de la pile.
    static func verifyCrashExcerpt() -> Bool {
        var lines: [String] = (0..<12).map { "20/12 04:46:0\($0 % 10).000 repère \($0)" }
        lines.append("signal 05")
        for i in 0..<40 {
            lines.append("\(i)   Keyboard                            0x0000000104a3c1d4 $s8Keyboard0A14ViewControllerC6numero\(i)yyF + \(100 + i)")
        }
        let text: String = crashExcerpt(lines) ?? ""
        let got: [String] = text.split(separator: "\n").map { String($0) }
        let framed = got.contains("signal 05") && got.contains { $0.hasPrefix("0 Keyboard $s8Keyboard") } && got.contains { $0.hasPrefix("25 Keyboard ") }
            && !got.contains { $0.hasPrefix("26 Keyboard ") } && !text.contains("0x") && got.first?.hasSuffix("repère 7") == true
        let calm = crashExcerpt((0..<30).map { "20/12 04:46:00.000 repère \($0)" }) == nil
        let ok = framed && calm
        print("RESULT carnet_plantage \(ok ? "yes" : "no") (pile \(framed), sans plantage \(calm), \(got.count) lignes)")
        return ok
    }

    /// La fin du carnet de ce démarrage-ci (le clavier qui ne s'affiche pas sans avoir redémarré, Brett 12/12).
    /// « brief » : sans les lignes qui ne font que fermer une étape (le rapport remonte ainsi plus loin, à longueur
    /// égale ; celui du 20/12 s'arrêtait juste avant le clavier qu'il fallait voir).
    static func recent(_ n: Int = 40, newestFirst: Bool = false, brief: Bool = false) -> String {
        guard let data = FileManager.default.contents(atPath: path), !data.isEmpty else { return "" }
        let text = String(decoding: data.suffix(brief ? 13_000 : 9000), as: UTF8.self)
        var all: [String] = text.split(separator: "\n").map { String($0) }
        if brief {
            all = all.filter { !$0.hasSuffix("disparition : fin") && !$0.contains(" mise en page : faite") && !$0.hasSuffix(" contrôleur libéré") }
        }
        let lines = all.suffix(n).map { undated(String($0.prefix(230))) }
        return (newestFirst ? Array(lines.reversed()) : lines).joined(separator: "\n")
    }

    /// Les dernières lignes du carnet d'avant, la plus récente en premier ; après un plantage, les derniers repères,
    /// le signal et le haut de la pile, dans l'ordre.
    static var previousShort: String {
        let lines = previous.split(separator: "\n").map { undated(String($0)) }
        if previousCrashed { return lines.joined(separator: "\n") }
        return Array(lines.suffix(12).reversed()).joined(separator: "\n")
    }

    /// Une ligne de pile sans ses blancs ni son adresse : « 3 Keyboard symbole + 124 ».
    private static func compact(_ line: String) -> String {
        let parts = line.split(separator: " ", omittingEmptySubsequences: true).filter { !$0.hasPrefix("0x") }
        return String(parts.joined(separator: " ").prefix(150))
    }

    /// Sans le jour (« 17/12 ») : le rapport doit tenir dans un message.
    private static func undated(_ line: String) -> String {
        let c = Array(line.prefix(6))
        guard c.count == 6, c[2] == "/", c[5] == " ", c[0].isNumber, c[3].isNumber else { return line }
        return String(line.dropFirst(6))
    }

    /// Les derniers démarrages du clavier (date et heure), gardés d'un démarrage à l'autre. Un clavier qui redémarre
    /// plusieurs fois en quelques minutes, c'est iOS qui le ferme (mémoire) ou un plantage : le clavier vide de Brett
    /// (15/12) vient-il de là ?
    private(set) static var starts: [String] = []
    private static var startsPath: String {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.path ?? NSTemporaryDirectory()
        return (dir as NSString).appendingPathComponent("foldboard-demarrages.txt")
    }
    private static func noteStart() {
        var list = (try? String(contentsOfFile: startsPath, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []
        list.append(clock.string(from: Date()))
        starts = Array(list.suffix(14))
        try? starts.joined(separator: "\n").write(toFile: startsPath, atomically: true, encoding: .utf8)
    }

    /// Un repère, écrit tout de suite. Le carnet repart de zéro quand il devient long (un seul démarrage peut durer
    /// des jours).
    static func step(_ what: String) {
        guard kbCrashFD >= 0 else { return }
        if written > 24_000 {
            ftruncate(kbCrashFD, 0)
            written = 0
        }
        let line = clock.string(from: Date()) + " " + what + "\n"
        let bytes = Array(line.utf8)
        written += bytes.count
        bytes.withUnsafeBufferPointer { _ = write(kbCrashFD, $0.baseAddress, $0.count) }
    }
}
