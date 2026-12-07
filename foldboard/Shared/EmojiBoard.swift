import UIKit

/// Les emojis, comme sur le clavier d'Apple : une touche 😀 ouvre une grille qui défile, rangée par catégories,
/// avec les récents en premier. « ABC » revient aux lettres.
enum KBEmoji {
    /// Tous les emojis (liste officielle d'Unicode, voir EmojiData.swift). Avant : une sélection d'environ 630.
    static var categories: [(symbol: String, list: [String])] { EmojiData.groups }

    // MARK: Tons de peau (appui long sur un emoji de personne, comme chez Apple ; retenu pour chaque emoji)
    private static let toneKey = "foldboard.emoji.tones"
    static func hasTones(_ e: String) -> Bool { EmojiData.tones[e] != nil }
    /// La version affichée et tapée : le ton choisi pour cet emoji, sinon le jaune par défaut.
    /// Les tons choisis, lus une fois : la grille demandait aux réglages pour chacun des 1 900 emojis à chaque mise
    /// en page (relu et copié à chaque fois : la grille mettait du temps à s'ouvrir).
    private static var tones: [String: String]?
    static func shown(_ base: String) -> String {
        if tones == nil { tones = (UserDefaults.standard.dictionary(forKey: toneKey) as? [String: String]) ?? [:] }
        return tones?[base] ?? base
    }
    static func remember(_ variant: String, for base: String) {
        var d = (UserDefaults.standard.dictionary(forKey: toneKey) as? [String: String]) ?? [:]
        d[base] = variant == base ? nil : variant
        tones = d
        UserDefaults.standard.set(d, forKey: toneKey)
    }

    private static let recentKey = "foldboard.emoji.recent"

    static var recent: [String] {
        get { UserDefaults.standard.stringArray(forKey: recentKey) ?? [] }
        set { UserDefaults.standard.set(Array(newValue.prefix(32)), forKey: recentKey) }
    }

    /// Les noms des emojis (en anglais, donnés par iOS), calculés une fois.
    private static let names: [(emoji: String, words: [String])] = {
        var seen = Set<String>(), out: [(String, [String])] = []
        for e in categories.flatMap({ $0.list }) where seen.insert(e).inserted {
            let base = e.unicodeScalars.filter { $0.value != 0xFE0F && $0.value != 0x200D }.map { String($0) }.joined()
            let n = (base.applyingTransform(.toUnicodeName, reverse: false) ?? "")
                .replacingOccurrences(of: "\\N{", with: " ").replacingOccurrences(of: "}", with: " ").lowercased()
            out.append((e, n.split(whereSeparator: { !$0.isLetter }).map(String.init)))
        }
        return out
    }()

    /// Des mots d'autres langues vers les noms anglais (les plus cherchés).
    private static let synonyms: [String: [String]] = [
        "coeur": ["heart"], "cœur": ["heart"], "amour": ["heart", "kiss", "love"], "rire": ["joy", "laughing", "rolling", "grinning"], "mdr": ["joy", "rolling"],
        "lol": ["joy", "rolling"], "pleur": ["crying", "tear"], "triste": ["sad", "pensive", "crying", "frowning", "disappointed"], "larme": ["tear", "crying"],
        "feu": ["fire"], "pouce": ["thumbs"], "merci": ["folded", "pray"], "priere": ["folded"], "prière": ["folded"], "fete": ["party", "confetti", "partying"],
        "fête": ["party", "confetti", "partying"], "chat": ["cat"], "chien": ["dog"], "soleil": ["sun"], "lune": ["moon"], "etoile": ["star"], "étoile": ["star"],
        "fleur": ["flower", "blossom", "rose", "tulip"], "bisou": ["kiss", "kissing"], "yeux": ["eyes"], "oeil": ["eye"], "main": ["hand"], "cadeau": ["gift", "present"],
        "gateau": ["cake"], "gâteau": ["cake"], "anniversaire": ["birthday"], "biere": ["beer"], "bière": ["beer"], "vin": ["wine"], "cafe": ["coffee", "hot"], "café": ["coffee", "hot"],
        "voiture": ["car", "automobile"], "avion": ["airplane"], "maison": ["house"], "argent": ["money", "dollar", "euro"], "content": ["smiling", "grinning", "happy"],
        "heureux": ["smiling", "grinning", "happy"], "sourire": ["smiling", "grinning"], "colere": ["angry", "pouting", "rage"], "colère": ["angry", "pouting", "rage"],
        "peur": ["fearful", "screaming", "anxious"], "dodo": ["sleeping", "zzz"], "malade": ["mask", "thermometer", "nauseated", "sneezing"], "bravo": ["clapping"],
        "applaudir": ["clapping"], "clin": ["winking"], "lunettes": ["sunglasses", "glasses"], "diable": ["devil", "imp"], "fantome": ["ghost"], "fantôme": ["ghost"],
        "caca": ["poo"], "singe": ["monkey"], "oiseau": ["bird"], "poisson": ["fish"], "arbre": ["tree"], "neige": ["snow", "snowflake"], "pluie": ["rain", "umbrella"],
        "drapeau": ["flag"], "valider": ["check"], "croix": ["cross"], "attention": ["warning"], "musique": ["music", "note"], "foot": ["soccer"], "ballon": ["ball"],
        "telephone": ["mobile", "phone"], "téléphone": ["mobile", "phone"], "ordinateur": ["laptop", "computer"], "livre": ["book"], "cle": ["key"], "clé": ["key"],
        "cochon": ["pig"], "vache": ["cow"], "lapin": ["rabbit"], "ours": ["bear"], "renard": ["fox"], "licorne": ["unicorn"], "pomme": ["apple"], "banane": ["banana"],
        "fraise": ["strawberry"], "pain": ["bread"], "fromage": ["cheese"], "glace": ["ice", "cream"], "bonbon": ["candy"], "chocolat": ["chocolate"], "ok": ["ok"],
        "bébé": ["baby"], "bebe": ["baby"], "femme": ["woman"], "homme": ["man"], "fille": ["girl"], "garçon": ["boy"], "garcon": ["boy"], "muscle": ["biceps", "flexed"],
        "fort": ["biceps", "flexed"], "cent": ["hundred"], "eclair": ["lightning", "high voltage"], "éclair": ["lightning", "high voltage"], "nuage": ["cloud"],
        "arc": ["rainbow"], "mer": ["wave", "water"], "plage": ["beach"], "montagne": ["mountain"], "velo": ["bicycle"], "vélo": ["bicycle"], "train": ["train", "locomotive"],
        "fusee": ["rocket"], "fusée": ["rocket"], "bougie": ["candle"], "ampoule": ["bulb"], "horloge": ["clock", "alarm"], "sablier": ["hourglass"],
        "cœurbrisé": ["broken"], "brisé": ["broken"], "nerd": ["nerd"], "cool": ["sunglasses", "cool"], "pensif": ["thinking"], "reflechir": ["thinking"], "réfléchir": ["thinking"],
        "chut": ["shushing"], "zut": ["grimacing"], "gene": ["grimacing", "flushed"], "gêne": ["grimacing", "flushed"], "chaud": ["hot", "fire"], "froid": ["cold", "freezing"],
        "fatigue": ["tired", "weary", "yawning"], "fatigué": ["tired", "weary", "yawning"], "ange": ["angel", "halo"], "robot": ["robot"], "extraterrestre": ["alien"],
        "danse": ["dancing", "dancer"], "course": ["running"], "sport": ["ball", "medal"], "trophee": ["trophy"], "trophée": ["trophy"], "medaille": ["medal"], "médaille": ["medal"],
        "corazon": ["heart"], "risa": ["joy", "laughing"], "herz": ["heart"], "lachen": ["joy", "laughing"], "cuore": ["heart"], "coração": ["heart"],
    ]

    /// Mots trop vagues pour désigner un emoji (« face », « sign »…) : jamais pris comme nom principal.
    private static let vague: Set<String> = ["with", "sign", "symbol", "of", "the", "and", "face", "mark", "button", "black",
        "white", "small", "large", "medium", "heavy", "square", "squared", "combining", "selector", "variation", "left", "right",
        "up", "down", "upper", "lower", "latin", "letter", "digit", "keycap", "regional", "indicator", "skin", "tone", "modifier",
        "type", "smiling", "open", "mouth", "eyes", "eye", "hand", "person", "in", "on", "at", "for", "from", "but"]
    /// Pour chaque emoji : son mot principal (le dernier mot précis de son nom : « red apple » → apple) et la longueur du nom.
    private static let heads: [(emoji: String, head: String, n: Int)] = {
        names.compactMap { item in
            guard let h = item.words.last(where: { !vague.contains($0) }) else { return nil }
            return (item.emoji, h, item.words.count)
        }
    }()

    /// L'emoji dont le nom principal est ce mot anglais (« apple » → 🍎), le plus simple d'abord ; sinon un nom court
    /// qui le contient (« beer » → 🍺 « beer mug ») ; ou rien.
    static func named(_ w: String) -> String? {
        guard w.count >= 3, !vague.contains(w) else { return nil }
        var best: (String, Int, Int)?
        for h in heads where h.head == w {
            if best == nil || h.n < best!.2 { best = (h.emoji, 0, h.n) }
        }
        if let best { return best.0 }
        // Un verbe en -ing au milieu d'un nom plus long (« doing » dans « person doing cartwheel ») ne désigne pas l'emoji.
        if w.count >= 5, w.hasSuffix("ing") { return nil }
        for item in names where item.words.count <= 3 && item.words.contains(w) {
            if best == nil || item.words.count < best!.2 { best = (item.emoji, 1, item.words.count) }
        }
        return best?.0
    }

    /// Les emojis dont le nom contient tous les mots cherchés (début de mot), les plus utilisés d'abord.
    static func search(_ query: String) -> [String] {
        let terms = query.lowercased().split(separator: " ").map(String.init).filter { !$0.isEmpty }
        guard !terms.isEmpty else { return Array(recent.prefix(12)) }
        let alts: [[String]] = terms.map { t in
            var a = [t]
            for (k, v) in synonyms where k.hasPrefix(t) && (t.count >= 3 || k == t) { a += v }
            return a
        }
        let rec = recent
        let found = names.filter { item in
            alts.allSatisfy { alt in alt.contains { a in item.words.contains { $0.hasPrefix(a) } } }
        }.map { $0.emoji }
        // Le ton choisi pour chaque emoji vaut aussi dans la recherche.
        return found.sorted { (rec.firstIndex(of: $0) ?? 99) < (rec.firstIndex(of: $1) ?? 99) }.map { Self.shown($0) }
    }

    static func used(_ e: String) {
        var r = recent.filter { $0 != e }
        r.insert(e, at: 0)
        recent = r
    }
}

/// La grille d'emojis : défile de côté, rangées de haut en bas, comme chez Apple.
final class EmojiBoard: UIView, UIScrollViewDelegate {
    var onEmoji: ((String) -> Void)?
    var onABC: (() -> Void)?
    var onDelete: (() -> Void)?
    /// Chercher un emoji par son nom (les lettres reviennent, les résultats s'affichent dans la barre).
    var onSearch: (() -> Void)?
    private let searchBtn = UIButton(type: .system)
    /// Un élément du presse-papier à coller.
    var onClip: ((String) -> Void)? { didSet { clips.onPaste = onClip } }
    /// Le presse-papier à la place des emojis (bouton 📋 de la barre du bas).
    private(set) var clipMode = false
    let clips = ClipboardList()
    private let clipBtn = UIButton(type: .system)

    private let scroll = UIScrollView()
    private let tapProxy = EmojiTapProxy()
    private let bar = UIView()
    private let abc = UIButton(type: .system)
    private let del = UIButton(type: .system)
    private var tabs: [UIButton] = []
    private var sections: [(start: CGFloat, list: [String])] = []
    /// Toutes les cases (position et emoji) ; seules celles à l'écran ont une étiquette. Avec plus de mille emojis
    /// dessinés d'un coup, le clavier dépassait la mémoire permise par iOS, qui le fermait et affichait son
    /// clavier anglais à la place.
    private var items: [(frame: CGRect, emoji: String)] = []
    private var shown: [Int: UILabel] = [:]
    private var pool: [UILabel] = []
    private var emojiFont = UIFont.systemFont(ofSize: 30)
    private var cellW: CGFloat = 40
    private var cellH: CGFloat = 40
    private var rows = 4
    private var favorites: [String] = []
    private var builtFor: CGSize = .zero
    private var deleteTimer: Timer?

    var textColor: UIColor = .label { didSet { restyle() } }
    var keyColor: UIColor = .systemGray4 { didSet { restyle() } }
    var accent: UIColor = .systemBlue { didSet { restyle() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        scroll.showsHorizontalScrollIndicator = false
        scroll.delegate = self
        scroll.delaysContentTouches = false
        addSubview(scroll)
        addSubview(bar)
        tapProxy.board = self
        scroll.addGestureRecognizer(UITapGestureRecognizer(target: tapProxy, action: #selector(EmojiTapProxy.tapped(_:))))
        let hold = UILongPressGestureRecognizer(target: tapProxy, action: #selector(EmojiTapProxy.held(_:)))
        hold.minimumPressDuration = 0.35
        scroll.addGestureRecognizer(hold)

        abc.setTitle("ABC", for: .normal)
        abc.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        abc.layer.cornerRadius = 8
        abc.addAction(UIAction { [weak self] _ in self?.onABC?() }, for: .touchUpInside)
        bar.addSubview(abc)

        del.setImage(UIImage(systemName: "delete.left"), for: .normal)
        del.layer.cornerRadius = 8
        del.addTarget(self, action: #selector(deleteDown), for: .touchDown)
        del.addTarget(self, action: #selector(deleteUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        bar.addSubview(del)

        clips.isHidden = true
        addSubview(clips)
        clipBtn.setImage(UIImage(systemName: "doc.on.clipboard", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .medium)), for: .normal)
        clipBtn.accessibilityLabel = L("Clipboard")
        clipBtn.addAction(UIAction { [weak self] _ in self?.setClipMode(!(self?.clipMode ?? false)) }, for: .touchUpInside)
        bar.addSubview(clipBtn)
        searchBtn.setImage(UIImage(systemName: "magnifyingglass", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .medium)), for: .normal)
        searchBtn.accessibilityLabel = L("Search emoji")
        searchBtn.addAction(UIAction { [weak self] _ in self?.onSearch?() }, for: .touchUpInside)
        bar.addSubview(searchBtn)
    }

    /// Ouvre ou ferme le presse-papier (à la place de la grille d'emojis).
    func setClipMode(_ on: Bool) {
        clipMode = on
        clips.isHidden = !on
        scroll.isHidden = on
        if on {
            // Ouvert à la main : on lit maintenant ce qui vient d'être copié (iOS peut demander l'autorisation).
            if clips.fullAccess { KBClipboard.shared.readPending() }
            clips.reload()
        }
        highlightTab()
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Les favoris de l'utilisateur viennent en tête, avec les récents.
    func configure(favorites: [String]) {
        if favorites != self.favorites {
            self.favorites = favorites
            builtFor = .zero
            setNeedsLayout()
        }
    }

    func reloadRecent() {
        builtFor = .zero
        setNeedsLayout()
    }

    /// Caché, on ne construit rien (pas d'images d'emojis en mémoire) : la grille se fait à l'ouverture.
    override var isHidden: Bool { didSet { if oldValue && !isHidden { setNeedsLayout() } } }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !isHidden, bounds.size != builtFor, bounds.width > 40 else { return }
        builtFor = bounds.size
        let barH: CGFloat = 40
        bar.frame = CGRect(x: 0, y: bounds.height - barH, width: bounds.width, height: barH)
        scroll.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height - barH - 4)
        clips.frame = scroll.frame
        rows = max(3, min(5, Int(scroll.bounds.height / 40)))
        cellH = scroll.bounds.height / CGFloat(rows)
        cellW = max(36, min(48, bounds.width / 8))

        for (_, l) in shown { l.isHidden = true; pool.append(l) }
        shown = [:]
        items = []
        bases = []
        sections = []
        var lists: [[String]] = []
        var first = KBEmoji.recent
        for f in favorites where !first.contains(f) { first.append(f) }
        lists.append(Array(first.prefix(rows * 6)))
        lists += KBEmoji.categories.map { $0.list }
        hideTones()

        var x: CGFloat = 0
        emojiFont = UIFont.systemFont(ofSize: min(32, cellH * 0.72))
        for l in pool { l.font = emojiFont }
        for list in lists {
            sections.append((x, list))
            for (i, e) in list.enumerated() {
                let col = i / rows, row = i % rows
                items.append((CGRect(x: x + CGFloat(col) * cellW, y: CGFloat(row) * cellH, width: cellW, height: cellH), KBEmoji.shown(e)))
                bases.append(e)
            }
            let cols = (list.count + rows - 1) / rows
            x += CGFloat(max(cols, 1)) * cellW + 10
        }
        scroll.contentSize = CGSize(width: x, height: scroll.bounds.height)
        showVisible()

        // La barre : ABC, une icône par catégorie, effacer.
        tabs.forEach { $0.removeFromSuperview() }
        tabs = []
        let side: CGFloat = 52
        abc.frame = CGRect(x: 4, y: 4, width: side, height: barH - 8)
        del.frame = CGRect(x: bounds.width - side - 4, y: 4, width: side, height: barH - 8)
        let symbols = ["clock"] + KBEmoji.categories.map { $0.symbol }
        // Le presse-papier juste après ABC, puis les catégories.
        let clipW: CGFloat = 40
        clipBtn.frame = CGRect(x: side + 6, y: 4, width: clipW, height: barH - 8)
        searchBtn.frame = CGRect(x: side + 6 + clipW, y: 4, width: clipW, height: barH - 8)
        let avail = bounds.width - 2 * side - 16 - 2 * clipW
        let tw = avail / CGFloat(symbols.count)
        for (i, s) in symbols.enumerated() {
            let b = UIButton(type: .system)
            b.setImage(UIImage(systemName: s, withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .medium)), for: .normal)
            b.frame = CGRect(x: side + 8 + 2 * clipW + CGFloat(i) * tw, y: 4, width: tw, height: barH - 8)
            b.tag = i
            b.addAction(UIAction { [weak self] _ in self?.jump(to: i) }, for: .touchUpInside)
            bar.addSubview(b)
            tabs.append(b)
        }
        restyle()
        highlightTab()
    }

    private func restyle() {
        abc.setTitleColor(textColor, for: .normal)
        abc.backgroundColor = keyColor
        del.tintColor = textColor
        del.backgroundColor = keyColor
        clips.textColor = textColor
        clips.keyColor = keyColor
        clips.accent = accent
        highlightTab()
    }

    private func jump(to i: Int) {
        if clipMode { setClipMode(false) }
        guard i < sections.count else { return }
        let x = min(sections[i].start, max(0, scroll.contentSize.width - scroll.bounds.width))
        scroll.setContentOffset(CGPoint(x: x, y: 0), animated: false)
        highlightTab()
    }

    private func highlightTab() {
        let x = scroll.contentOffset.x + 1
        var current = 0
        for (i, s) in sections.enumerated() where s.start <= x { current = i }
        for (i, b) in tabs.enumerated() { b.tintColor = !clipMode && i == current ? accent : textColor.withAlphaComponent(0.45) }
        clipBtn.tintColor = clipMode ? accent : textColor.withAlphaComponent(0.45)
        searchBtn.tintColor = textColor.withAlphaComponent(0.45)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if tonePicker != nil, scrollView.isDragging { hideTones() }
        showVisible()
        highlightTab()
    }

    /// N'affiche que les emojis à l'écran (et un peu autour), en réutilisant les étiquettes.
    /// Libère les étiquettes d'emojis (chacune garde son image en mémoire, même cachée) : à la fermeture des emojis,
    /// quand le clavier disparaît, et quand iOS manque de mémoire. Elles se recréent à la prochaine ouverture.
    /// Les étiquettes rangées (hors écran) : libérées quand la mémoire monte, emojis ouverts.
    func trimPool() {
        for l in pool { l.removeFromSuperview() }
        pool = []
    }

    func releaseMemory() {
        // Effacer tenu au moment où le clavier part : la répétition s'arrête.
        deleteTimer?.invalidate()
        deleteTimer = nil
        for l in shown.values { l.removeFromSuperview() }
        for l in pool { l.removeFromSuperview() }
        shown = [:]
        pool = []
        builtFor = .zero
    }

    private func showVisible() {
        let w = max(scroll.bounds.width, 1)
        // L'écran et un quart de chaque côté (avant : deux écrans entiers) : sur le Duo ouvert, la grille d'emojis
        // gardait trop d'images en mémoire.
        let minX = scroll.contentOffset.x - w * 0.25, maxX = scroll.contentOffset.x + w * 1.25
        var want = Set<Int>()
        for (i, it) in items.enumerated() where it.frame.maxX >= minX && it.frame.minX <= maxX { want.insert(i) }
        for (i, l) in shown where !want.contains(i) {
            l.isHidden = true
            // Sans texte, l'étiquette rangée ne garde plus l'image de son emoji.
            l.text = nil
            pool.append(l)
            shown[i] = nil
        }
        for i in want where shown[i] == nil {
            let l: UILabel
            if let r = pool.popLast() {
                l = r
            } else {
                l = UILabel()
                l.font = emojiFont
                l.textAlignment = .center
                scroll.addSubview(l)
            }
            l.transform = .identity
            // L'étiquette juste à la taille de l'emoji (pas toute la case) : une image plus petite en mémoire.
            let f = items[i].frame
            let side = min(f.width, f.height, ceil(emojiFont.lineHeight) + 4)
            l.frame = CGRect(x: f.midX - side / 2, y: f.midY - side / 2, width: side, height: side)
            l.text = items[i].emoji
            l.isHidden = false
            shown[i] = l
        }
    }

    /// L'emoji de base de chaque case (les cases affichent le ton choisi).
    private var bases: [String] = []
    private var tonePicker: UIView?

    private func hideTones() {
        tonePicker?.removeFromSuperview()
        tonePicker = nil
    }

    /// Appui long sur un emoji de personne : les six versions (jaune et cinq tons) au-dessus de la case.
    @objc fileprivate func held(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began else { return }
        let p = g.location(in: scroll)
        guard let i = items.firstIndex(where: { $0.frame.contains(p) }), i < bases.count else { return }
        let base = bases[i]
        guard let variants = EmojiData.tones[base] else { return }
        hideTones()
        let all = [base] + variants
        let cw: CGFloat = 44, h: CGFloat = 50
        let w = cw * CGFloat(all.count) + 8
        let cell = scroll.convert(items[i].frame, to: self)
        let x = min(max(4, cell.midX - w / 2), bounds.width - w - 4)
        let y = max(2, cell.minY - h - 4)
        let box = UIView(frame: CGRect(x: x, y: y, width: w, height: h))
        box.backgroundColor = keyColor
        box.layer.cornerRadius = 14
        box.layer.cornerCurve = .continuous
        box.layer.shadowColor = UIColor.black.cgColor
        box.layer.shadowOpacity = 0.25
        box.layer.shadowRadius = 8
        box.layer.shadowOffset = CGSize(width: 0, height: 2)
        let current = KBEmoji.shown(base)
        for (k, e) in all.enumerated() {
            let b = UIButton(type: .system)
            b.setTitle(e, for: .normal)
            b.titleLabel?.font = UIFont.systemFont(ofSize: 30)
            b.frame = CGRect(x: 4 + CGFloat(k) * cw, y: 3, width: cw, height: h - 6)
            if e == current { b.backgroundColor = accent.withAlphaComponent(0.25); b.layer.cornerRadius = 10 }
            b.addAction(UIAction { [weak self] _ in
                KBEmoji.remember(e, for: base)
                KBEmoji.used(e)
                self?.onEmoji?(e)
                self?.hideTones()
                if let self, i < self.items.count {
                    self.items[i].emoji = e
                    self.shown[i]?.text = e
                }
            }, for: .touchUpInside)
            box.addSubview(b)
        }
        addSubview(box)
        tonePicker = box
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    @objc fileprivate func tapped(_ g: UITapGestureRecognizer) {
        if tonePicker != nil { hideTones(); return }
        let p = g.location(in: scroll)
        guard let i = items.firstIndex(where: { $0.frame.contains(p) }) else { return }
        let e = items[i].emoji
        guard let l = shown[i] else { KBEmoji.used(e); onEmoji?(e); return }
        UIView.animate(withDuration: 0.08, animations: { l.transform = CGAffineTransform(scaleX: 1.3, y: 1.3) }) { _ in
            UIView.animate(withDuration: 0.1) { l.transform = .identity }
        }
        KBEmoji.used(e)
        onEmoji?(e)
    }

    @objc private func deleteDown() {
        onDelete?()
        deleteTimer?.invalidate()
        deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in self?.onDelete?() }
        }
    }

    @objc private func deleteUp() {
        deleteTimer?.invalidate()
        deleteTimer = nil
    }
}

/// Le geste retient sa cible : ce relais ne retient pas la grille, sinon elle reste en mémoire.
private final class EmojiTapProxy: NSObject {
    weak var board: EmojiBoard?
    @objc func tapped(_ g: UITapGestureRecognizer) { board?.tapped(g) }
    @objc func held(_ g: UILongPressGestureRecognizer) { board?.held(g) }
}
