import SwiftUI

// MARK: - Accueil
//
// Une table couverte de papier. En haut, les jeux à la une, en feuilles qu'on fait glisser.
// Puis « Reprendre », et tous les jeux en cartes pliées, qu'on trie d'un geste : à deux, en soirée,
// la magie du Duo, seul, pour les enfants. Les jeux encore fermés montrent un cadenas.

struct HubView: View {
    @Environment(AppState.self) private var app
    @Environment(StoreManager.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showLeaderboardHelp = false
    @State private var showSettings = false
    @State private var howTo: GameID?
    @State private var unlocking: GameID?
    @State private var choosing = false
    @State private var featuredID: GameID?
    /// Dernière page choisie par le défilement automatique (pour reconnaître un glissement du doigt).
    @State private var autoFeatured: GameID?
    @State private var lastSwipe = Date.distantPast
    @State private var showPostures = false
    @AppStorage("hub.shelf") private var shelfID = "all"
    @State private var query = ""
    @FocusState private var searching: Bool

    static let newGames: Set<GameID> = [.sisyphe, .peche, .golf, .comete, .cascade, .bataille, .carres, .mines]

    /// Les jeux à la une : ceux qui donnent le plus envie, et qui montrent ce que le Duo sait faire.
    static let featured: [GameID] = [.duels, .tape, .chifoumi, .boite, .croco, .sourire, .mots, .coupDoeil]

    /// L'ordre de « Tous » : les plus parlants d'abord.
    static let allOrder: [GameID] = {
        let curated: [GameID] = [.sisyphe, .peche, .golf, .comete, .cascade, .bataille, .carres, .mines, .duels, .tape, .chifoumi, .boite, .mots, .sourire, .croco, .coupDoeil, .doigts, .rayon, .airHockey, .dessine, .bombe,
                                 .puissance, .briques, .bonneteau, .pliou, .luciole, .morpion, .billard, .filet,
                                 .bascule, .chess, .draughts, .soleil, .ferme, .ecole, .piano]
        return curated + GameID.allCases.filter { !curated.contains($0) }
    }()

    struct Shelf: Identifiable {
        let id: String
        let title: String
        let symbol: String
        let games: [GameID]
    }

    private var shelves: [Shelf] {
        [
            Shelf(id: "all", title: L("Tous"), symbol: "square.grid.2x2.fill", games: Self.allOrder),
            Shelf(id: "new", title: L("Nouveautés"), symbol: "sparkle", games: Self.allOrder.filter { Self.newGames.contains($0) }),
            Shelf(id: "everywhere", title: L("Tous les iPhone"), symbol: "iphone",
                  games: Self.allOrder.filter { $0.playsEverywhere }),
            Shelf(id: "duo", title: L("À deux"), symbol: "person.2.fill",
                  games: [.golf, .bataille, .carres, .duels, .tape, .chifoumi, .airHockey, .puissance, .morpion, .billard, .chess, .draughts, .bonneteau]),
            Shelf(id: "party", title: L("En soirée"), symbol: "party.popper.fill",
                  games: [.tape, .mots, .sourire, .croco, .dessine, .bombe, .chifoumi, .soleil]),
            Shelf(id: "magic", title: L("La magie du Duo"), symbol: "sparkles",
                  games: [.sisyphe, .boite, .coupDoeil, .chifoumi, .sourire, .doigts, .luciole, .pliou, .ferme]),
            Shelf(id: "fold", title: L("Seul"), symbol: "person.fill",
                  games: [.sisyphe, .peche, .comete, .cascade, .mines, .golf, .rayon, .bascule, .briques, .filet, .boite, .coupDoeil, .pliou, .ferme]),
            Shelf(id: "kids", title: L("Enfants"), symbol: "graduationcap.fill",
                  games: [.peche, .golf, .mines, .carres, .doigts, .ecole, .chifoumi, .piano, .croco, .pliou, .morpion, .puissance])
        ]
    }

    static func fishCaught() -> Int {
        guard let data = UserDefaults.standard.data(forKey: "peche.best"),
              let d = try? JSONDecoder().decode([String: Int].self, from: data) else { return 0 }
        return d.count
    }

    private var shelf: Shelf { shelves.first { $0.id == shelfID } ?? shelves[0] }

    private var hasPass: Bool { store.hasEverything }

    private func unlocked(_ game: GameID) -> Bool { app.isUnlocked(game, hasPass: hasPass) }
    private func playable(_ game: GameID) -> Bool { app.isPlayable(game, hasPass: hasPass) }
    private var daily: GameID? { app.dailyGame(hasPass: hasPass) }

    private func open(_ game: GameID) {
        if playable(game) {
            app.route = game.route
        } else {
            unlocking = game
        }
    }

    var body: some View {
        ScrollViewReader { reader in
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                topBar
                    .padding(.horizontal, 20)
                featured
                if !hasPass && app.lockedCount > 0 {
                    keysCard
                        .padding(.horizontal, 20)
                }
                if let d = daily {
                    dailyCard(d)
                        .padding(.horizontal, 20)
                }
                if let last = app.lastPlayed, unlocked(last) {
                    resume(last)
                        .padding(.horizontal, 20)
                }
                library
                    .id("library")
                if !hasPass { passCard.padding(.horizontal, 20) }
                postureLegend
                    .padding(.horizontal, 20)
            }
            .padding(.top, 8)
            .padding(.bottom, 32)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        #if DEBUG
        .task {
            // Captures d'écran : les feuilles de l'accueil, et la grille des jeux.
            let shot = UserDefaults.standard.string(forKey: "screenshotRoute") ?? ""
            try? await Task.sleep(nanoseconds: 700_000_000)
            switch shot {
            case "settings": showSettings = true
            case "howto": howTo = .boite
            case "unlock": unlocking = .ferme
            case "games": reader.scrollTo("library", anchor: .top)
            case "party":
                shelfID = "party"
                reader.scrollTo("library", anchor: .top)
            default: break
            }
        }
        #endif
        }
        // Le fond de papier est dessiné par RootView.
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environment(app)
                .environment(store)
        }
        .sheet(item: $howTo) { game in HowToSheet(game: game) }
        .sheet(item: $unlocking) { game in
            UnlockSheet(game: game) {
                unlocking = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { app.route = game.route }
            }
            .environment(app)
            .environment(store)
        }
        .sheet(isPresented: $choosing) {
            ChooseGameSheet { game in
                choosing = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { unlocking = game }
            }
            .environment(app)
            .environment(store)
        }
    }

    // MARK: Barre du haut

    private var topBar: some View {
        HStack(spacing: 12) {
            OrigamoMark()
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "Origamo")
                    .font(.paperTitle(32, weight: .bold))
                    .foregroundStyle(Paper.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(L("\(GameID.allCases.count) jeux à jouer en pliant"))
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(Paper.inkSoft)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if !hasPass {
                Button {
                    app.showPass = true
                } label: {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Paper.ink)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Theme.gold.paperTone()).shadow(color: Paper.shadow.opacity(0.22), radius: 6, y: 3))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(L("Pass Origamo"))
            }
            IconButton(symbol: "trophy.fill", label: L("Classements")) {
                if !GameCenter.shared.show() { showLeaderboardHelp = true }
            }
            IconButton(symbol: "gearshape.fill", label: L("Réglages")) { showSettings = true }
        }
        .alert(L("Classements"), isPresented: $showLeaderboardHelp) {
            Button(L("OK"), role: .cancel) {}
        } message: {
            Text(L("Les classements passent par Game Center. Connecte-toi dans Réglages de l'iPhone, puis Game Center, et reviens ici."))
        }
    }

    // MARK: À la une

    private var featured: some View {
        VStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(Self.featured) { game in
                        HeroCard(game: game, locked: !playable(game), isNew: Self.newGames.contains(game),
                                 daily: game == .coupDoeil, animate: !reduceMotion) {
                            open(game)
                        }
                        .containerRelativeFrame(.horizontal)
                        .id(game)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.leading, 20, for: .scrollContent)
            .contentMargins(.trailing, 44, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $featuredID)
            .scrollClipDisabled()
            .frame(height: 222)
            .onChange(of: featuredID) { _, new in
                if new != autoFeatured { lastSwipe = Date() }
            }
            .task {
                // Les feuilles défilent toutes seules, doucement, sauf si on vient d'en faire glisser une.
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 6_000_000_000)
                    guard !reduceMotion, Date().timeIntervalSince(lastSwipe) > 12 else { continue }
                    let current = Self.featured.firstIndex(of: featuredID ?? Self.featured[0]) ?? 0
                    let next = Self.featured[(current + 1) % Self.featured.count]
                    autoFeatured = next
                    withAnimation(.easeInOut(duration: 0.6)) { featuredID = next }
                }
            }

            HStack(spacing: 6) {
                ForEach(Self.featured) { game in
                    let on = game == (featuredID ?? Self.featured[0])
                    Capsule()
                        .fill(on ? Paper.ink : Paper.ink.opacity(0.18))
                        .frame(width: on ? 18 : 6, height: 6)
                }
            }
            .animation(.snappy, value: featuredID)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
        }
    }

    // MARK: Clés

    private func dailyCard(_ game: GameID) -> some View {
        Button {
            open(game)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: game.symbol)
                    .font(.system(size: 26, weight: .bold))
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(.white.opacity(0.5)))
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Jeu du jour")).font(.system(.caption, design: .rounded, weight: .heavy)).opacity(0.7)
                    Text(game.title).font(.paperTitle(22)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(L("Gratuit pour tout le monde aujourd'hui")).font(.system(.caption, design: .rounded, weight: .bold)).opacity(0.7)
                }
                Spacer(minLength: 0)
                Image(systemName: "play.fill").font(.system(size: 18, weight: .black))
            }
            .foregroundStyle(Paper.ink)
            .padding(14)
            .background(PaperSheet(color: game.paper, cornerRadius: 22, lift: 0.8))
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Jeu du jour : \(game.title), gratuit aujourd'hui"))
        .accessibilityAddTraits(.isButton)
    }

    private var keysCard: some View {
        let need = app.gamesPerKey
        let progress = Double(app.keyProgress) / Double(max(1, need))
        return Button {
            if app.keys > 0 { choosing = true } else { app.showPass = true }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(Paper.ink.opacity(0.1), lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: app.keys > 0 ? 1 : CGFloat(progress))
                        .stroke(Paper.gold, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "key.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Paper.gold)
                }
                .frame(width: 58, height: 58)
                VStack(alignment: .leading, spacing: 3) {
                    if app.keys > 0 {
                        Text(app.keys > 1 ? L("\(app.keys) clés à utiliser !") : L("Une clé à utiliser !"))
                            .font(.paperTitle(20))
                        Text(L("Choisis le prochain jeu à débloquer"))
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .foregroundStyle(Paper.inkSoft)
                    } else {
                        Text(L("\(app.lockedCount) jeux à débloquer"))
                            .font(.paperTitle(20))
                        Text(need - app.keyProgress > 1 ? L("Encore \(need - app.keyProgress) parties pour gagner une clé") : L("Encore 1 partie pour gagner une clé"))
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .foregroundStyle(Paper.inkSoft)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: app.keys > 0 ? "chevron.right" : "crown.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(app.keys > 0 ? Paper.ink : Paper.gold)
            }
            .foregroundStyle(Paper.ink)
            .padding(16)
            .background(PaperSheet(color: app.keys > 0 ? Paper.note : Paper.sheet, cornerRadius: 22, ear: app.keys > 0 ? 18 : 0, lift: 0.8))
        }
        .buttonStyle(PressableStyle())
    }

    private func resume(_ game: GameID) -> some View {
        Button {
            app.route = game.route
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    PaperSheet(color: game.paper, cornerRadius: 12, lift: 0.4)
                    Image(systemName: game.symbol)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(Paper.ink)
                }
                .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("Reprendre"))
                        .font(.system(.caption, design: .rounded, weight: .heavy))
                        .foregroundStyle(Paper.inkSoft)
                    Text(game.title)
                        .font(.paperTitle(19))
                        .foregroundStyle(Paper.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 8)
                Image(systemName: "play.fill")
                    .font(.system(size: 14, weight: .black))
                    .foregroundStyle(Paper.sheet)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Paper.ink))
            }
            .padding(10)
            .padding(.trailing, 4)
            .background(PaperSheet(color: Paper.sheet, cornerRadius: 22, lift: 0.7))
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L("Reprendre") + ", " + game.title)
    }

    // MARK: Les jeux

    /// Recherche : sans tenir compte des majuscules ni des accents, dans le nom, la phrase d'accroche et le nombre de joueurs.
    private var results: [GameID] {
        let q = query.trimmingCharacters(in: .whitespaces).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        guard !q.isEmpty else { return shelf.games }
        return Self.allOrder.filter { g in
            [g.title, g.tagline, g.players].contains { $0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current).contains(q) }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Paper.ink.opacity(0.5))
            TextField(L("Chercher un jeu"), text: $query)
                .focused($searching)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .foregroundStyle(Paper.ink)
            if !query.isEmpty {
                Button { query = ""; searching = false } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Paper.ink.opacity(0.4))
                }
                .accessibilityLabel(L("Effacer"))
            }
        }
        .font(.system(.body, design: .rounded, weight: .semibold))
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Capsule().fill(Paper.sheet).shadow(color: Paper.shadow.opacity(0.10), radius: 3, y: 2))
        .overlay(Capsule().stroke(Paper.shadow.opacity(0.08), lineWidth: 0.75))
        .padding(.horizontal, 20)
    }

    private var library: some View {
        VStack(alignment: .leading, spacing: 4) {
            searchField
                .padding(.bottom, 4)
            if query.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(shelves) { item in
                        let on = item.id == shelf.id
                        Button {
                            Haptics.tap()
                            withAnimation(.snappy(duration: 0.3)) { shelfID = item.id }
                        } label: {
                            Label(item.title, systemImage: item.symbol)
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .lineLimit(1)
                                .padding(.horizontal, 14)
                                .frame(height: 38)
                                .foregroundStyle(on ? Paper.sheet : Paper.ink)
                                .background(
                                    Capsule()
                                        .fill(on ? Paper.ink : Paper.sheet)
                                        .shadow(color: Paper.shadow.opacity(on ? 0.25 : 0.10), radius: on ? 6 : 3, y: 2)
                                )
                                .overlay(Capsule().stroke(Paper.shadow.opacity(on ? 0 : 0.08), lineWidth: 0.75))
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
            .scrollClipDisabled()
            } else if results.isEmpty {
                Text(L("Aucun jeu ne correspond."))
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(Paper.ink.opacity(0.6))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
            } else {
                Text(L("\(results.count) jeux trouvés"))
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(Paper.ink.opacity(0.6))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 6)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 14)], spacing: 14) {
                ForEach(results) { game in
                    GameCard(game: game, locked: !playable(game), isNew: Self.newGames.contains(game),
                             progress: game == daily ? L("Gratuit aujourd'hui") : progress(for: game),
                             note: app.canTry(game) ? L("Essai gratuit") : nil, daily: game == daily) {
                        open(game)
                    } onHelp: {
                        howTo = game
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)
        }
    }

    private func progress(for game: GameID) -> String? {
        switch game {
        case .rayon: return L("\(app.rayonSolved.count) / \(RayonLevel.all.count) niveaux")
        case .bascule: return L("\(app.basculeStars.count) / \(BasculeLevel.all.count) niveaux")
        case .tape: return (app.tapeBest.values.max() ?? 0) > 0 ? L("Record : \(app.tapeBest.values.max() ?? 0) tapes") : L("2 joueurs")
        case .duels: return app.duelsGames > 0 ? L("\(app.duelsGames) partie\(app.duelsGames > 1 ? "s" : "")") : L("\(DuelsGame.Kind.allCases.count) mini-duels")
        case .mots: return app.motsBest > 0 ? L("Record : \(app.motsBest) mots") : L("En équipes")
        case .chifoumi: return app.chifoumiGames > 0 ? L("\(app.chifoumiGames) partie\(app.chifoumiGames > 1 ? "s" : "")") : L("Sans toucher l'écran")
        case .doigts: return app.doigtsStars.isEmpty ? L("3 niveaux") : L("\(app.doigtsStars.values.reduce(0, +)) / 9 étoiles")
        case .sourire: return app.sourireBest > 0 ? L("Record : \(String(format: "%.1f", app.sourireBest)) s") : L("2 joueurs et plus")
        case .boite: return L("\(app.boiteStars.count) / \(BoiteLevel.count) boîtes")
        case .croco: return app.crocoBest > 0 ? L("Record : \(app.crocoBest) dents") : L("1 à 6 joueurs")
        case .coupDoeil: return app.oeilStreak > 0 ? L("Série : \(app.oeilStreak) jour\(app.oeilStreak > 1 ? "s" : "")") : L("Un défi par jour")
        case .bombe: return app.bombeGames > 0 ? L("\(app.bombeGames) partie\(app.bombeGames > 1 ? "s" : "")") : L("3 à 8 joueurs")
        case .dessine: return app.dessineWords > 0 ? L("\(app.dessineWords) mot\(app.dessineWords > 1 ? "s" : "") deviné\(app.dessineWords > 1 ? "s" : "")") : L("3 joueurs et plus")
        case .briques: return L("\(app.briquesStars.count) / \(BriquesLevel.count) niveaux")
        case .bonneteau: return app.bonneteauBest > 0 ? L("Record seul : niveau \(app.bonneteauBest)") : L("À deux ou seul")
        case .morpion: return app.morpionWins > 0 ? L("\(app.morpionWins) victoire\(app.morpionWins > 1 ? "s" : "")") : L("Classique et super morpion")
        case .puissance: return app.puissanceWins > 0 ? L("\(app.puissanceWins) victoire\(app.puissanceWins > 1 ? "s" : "")") : L("Contre l'ordi ou à deux")
        case .pliou: return app.pliouDays > 0 ? L("\(app.pliouDays) jour\(app.pliouDays > 1 ? "s" : "") avec Pliou") : L("Un œuf t'attend")
        case .filet: return app.filetWins > 0 ? L("\(app.filetWins) victoire\(app.filetWins > 1 ? "s" : "")") : nil
        case .airHockey: return L("Premier à 7 buts")
        case .billard: return app.billardWins > 0 ? L("\(app.billardWins) victoire\(app.billardWins > 1 ? "s" : "")") : nil
        case .chess: return app.chessGames > 0 ? L("\(app.chessGames) partie\(app.chessGames > 1 ? "s" : "")") : nil
        case .draughts: return app.draughtsGames > 0 ? L("\(app.draughtsGames) partie\(app.draughtsGames > 1 ? "s" : "")") : nil
        case .luciole: return app.lucioleBest > 0 ? L("Record : \(app.lucioleBest) lumières") : nil
        case .ecole: return app.ecoleLessons > 0 ? L("\(app.ecoleLessons) leçon\(app.ecoleLessons > 1 ? "s" : "")") : L("5 classes")
        case .piano: return L("\(PianoSong.all.count) morceaux")
        case .soleil: return app.soleilGames > 0 ? L("\(app.soleilGames) partie\(app.soleilGames > 1 ? "s" : "")") : nil
        case .bataille: return L("Contre l'ordi ou à deux")
        case .carres: return L("Contre l'ordi ou à deux")
        case .mines: return L("Trois tailles de grille")
        case .peche:
            let n = Self.fishCaught()
            return n > 0 ? L("\(n) / \(FishSpecies.all.count) espèces") : L("15 prises à trouver")
        case .golf:
            let b = UserDefaults.standard.integer(forKey: "golf.best")
            return b > 0 ? L("Record : \(b) coups") : L("9 trous, seul ou à deux")
        case .comete:
            let b = UserDefaults.standard.integer(forKey: "comete.best")
            return b > 0 ? L("Record : \(b)") : L("Un shoot'em up pixel")
        case .sisyphe: return L("Un jouet sans fin")
        case .cascade: return CascadeGame.format(UserDefaults.standard.double(forKey: "cascade.balance")) == "0" ? L("Ta machine à pièces") : L("\(CascadeGame.format(UserDefaults.standard.double(forKey: "cascade.balance"))) pièces")
        case .ferme: return BuildFlags.realTrees ? L("\(app.fermeSpecies.count) / \(FermePlant.all.count) plantes · un vrai arbre")
                                                 : L("\(app.fermeSpecies.count) / \(FermePlant.all.count) plantes")
        }
    }

    // MARK: Pass

    private var passCard: some View {
        Button {
            app.showPass = true
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 24, weight: .bold))
                    Text(L("Pass Origamo"))
                        .font(.paperTitle(26))
                    Spacer()
                    Text(store.pass?.displayPrice ?? "")
                        .font(.system(.title3, design: .rounded, weight: .black))
                }
                Text(L("Tous les jeux tout de suite, 8 mini-duels de plus et tous les niveaux. Un seul achat, sans abonnement ni publicité."))
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(Paper.ink.opacity(0.75))
                Text(L("Tout débloquer"))
                    .font(.system(.headline, design: .rounded, weight: .black))
                    .padding(.horizontal, 20)
                    .frame(height: 44)
                    .background(Capsule().fill(Paper.ink))
                    .foregroundStyle(Paper.sheet)
            }
            .foregroundStyle(Paper.ink)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PaperSheet(color: Theme.gold.paperTone(), cornerRadius: 26, ear: 26, lift: 1))
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: Les positions du Duo

    private var postureLegend: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { showPostures.toggle() }
            } label: {
                HStack {
                    Label(L("Comment tenir ton Duo"), systemImage: "iphone.gen3")
                        .font(.paperTitle(18))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .bold))
                        .rotationEffect(.degrees(showPostures ? 180 : 0))
                }
                .foregroundStyle(Paper.ink)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showPostures {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach([Posture.closedOpen, .openClose, .book, .fold, .lShape, .flat, .closed, .standing], id: \.self) { p in
                        HStack(spacing: 10) {
                            PostureIcon(posture: p, color: Paper.ink, lineWidth: 2.6)
                                .frame(width: 44, height: 32)
                                .accessibilityHidden(true)
                            Text(p.label)
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .foregroundStyle(Paper.ink.opacity(0.85))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Paper.cream))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .padding(16)
        .background(PaperSheet(color: Paper.sheet, cornerRadius: 22, lift: 0.7))
    }
}

/// Une grande feuille « à la une » : couleur du jeu, coin corné, symbole qui flotte, nom, phrase, position du Duo.
struct HeroCard: View {
    let game: GameID
    let locked: Bool
    let isNew: Bool
    let daily: Bool
    let animate: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Label(daily ? L("Défi du jour") : L("À la une"), systemImage: daily ? "calendar" : "sparkles")
                        .font(.system(.caption, design: .rounded, weight: .heavy))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Paper.ink))
                        .foregroundStyle(Paper.sheet)
                    if isNew { NewBadge() }
                    if locked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 12, weight: .black))
                            .foregroundStyle(Paper.ink)
                    }
                }
                Spacer(minLength: 4)
                Text(game.title)
                    .font(.paperTitle(34))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(Paper.ink)
                Text(game.tagline)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(Paper.ink.opacity(0.72))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 320, alignment: .leading)
                HStack(spacing: 10) {
                    Label(locked ? L("Débloquer") : L("Jouer"), systemImage: locked ? "lock.open.fill" : "play.fill")
                        .font(.system(.headline, design: .rounded, weight: .heavy))
                        .padding(.horizontal, 18)
                        .frame(height: 44)
                        .background(Capsule().fill(Paper.ink))
                        .foregroundStyle(Paper.sheet)
                    PostureBadge(posture: game.posture, players: game.players, dark: true)
                }
                .padding(.top, 6)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(alignment: .topTrailing) {
                FloatingSymbol(symbol: game.symbol, animate: animate)
                    .padding(.top, 30)
                    .padding(.trailing, 16)
            }
            .background(PaperSheet(color: game.paper, cornerRadius: 28, ear: 30, lift: 1.1))
            .padding(.vertical, 6)
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("\(game.title). \(game.tagline). \(game.posture.label), \(game.players)."))
        .accessibilityHint(locked ? L("Jeu à débloquer") : L("Ouvre le jeu"))
        .accessibilityAddTraits(.isButton)
    }
}

/// Une carte de jeu : une feuille pliée de la couleur du jeu, coin corné, grand symbole, nom, et un cadenas si le jeu est fermé.
struct GameCard: View {
    let game: GameID
    let locked: Bool
    let isNew: Bool
    let progress: String?
    /// Sous un jeu fermé (ex. « Essai gratuit »).
    var note: String? = nil
    var daily = false
    let onPlay: () -> Void
    let onHelp: () -> Void

    var body: some View {
        Button(action: onPlay) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    ZStack {
                        Circle().fill(.white.opacity(0.45))
                        Circle().stroke(Paper.ink.opacity(0.18), lineWidth: 0.75)
                        PostureIcon(posture: game.posture, color: Paper.ink, lineWidth: 2.2)
                            .padding(8)
                    }
                    .frame(width: 38, height: 38)
                    if locked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 12, weight: .black))
                            .foregroundStyle(Paper.sheet)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Paper.ink))
                    } else if daily {
                        DailyBadge()
                    } else if isNew {
                        NewBadge()
                    }
                    Spacer(minLength: 0)
                }
                Spacer(minLength: 8)
                Image(systemName: game.symbol)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Paper.ink)
                    .accessibilityHidden(true)
                Text(game.title)
                    .font(.paperTitle(17))
                    .foregroundStyle(Paper.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                Text(locked ? (note ?? L("Une clé pour l'ouvrir")) : (progress ?? game.players))
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(Paper.ink.opacity(0.66))
                    .lineLimit(2)
                CompatibilityTag(everywhere: game.playsEverywhere)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 178, alignment: .topLeading)
            .background(alignment: .bottomTrailing) {
                Image(systemName: game.symbol)
                    .font(.system(size: 64, weight: .bold))
                    .foregroundStyle(Paper.ink.opacity(0.08))
                    .rotationEffect(.degrees(-12))
                    .padding(10)
                    .accessibilityHidden(true)
            }
            .background(PaperSheet(color: game.paper, cornerRadius: 22, ear: 22, lift: 0.8))
            .saturation(locked ? 0.3 : 1)
            .opacity(locked ? 0.85 : 1)
        }
        .buttonStyle(PressableStyle())
        .contextMenu {
            Button {
                onHelp()
            } label: {
                Label(L("Comment jouer"), systemImage: "questionmark.circle")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("\(game.title). \(game.tagline). \(game.posture.label), \(game.players)."))
        .accessibilityHint(locked ? L("Jeu à débloquer") : L("Ouvre le jeu"))
        .accessibilityAddTraits(.isButton)
    }
}

/// Sur quels iPhone le jeu se joue le mieux : tous, ou pensé pour le Duo (jouable au doigt ailleurs).
struct CompatibilityTag: View {
    let everywhere: Bool

    var body: some View {
        Label(everywhere ? L("Tous les iPhone") : L("Pensé pour le Duo"),
              systemImage: everywhere ? "iphone" : "rectangle.portrait.on.rectangle.portrait.fill")
            .font(.system(size: 10.5, weight: .heavy, design: .rounded))
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 7)
            .frame(height: 20)
            .background(Capsule().fill(everywhere ? Color(hex: 0x1F9D6B).opacity(0.16) : Color(hex: 0x7A4DFF).opacity(0.16)))
            .foregroundStyle(everywhere ? Color(hex: 0x15734E) : Color(hex: 0x5A2FD9))
            .accessibilityHidden(true)
    }
}

// MARK: - Débloquer un jeu

/// La fiche d'un jeu fermé : ce qu'il propose, et comment l'ouvrir (une clé, ou le Pass).
struct UnlockSheet: View {
    let game: GameID
    let onUnlocked: () -> Void
    @Environment(AppState.self) private var app
    @Environment(StoreManager.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Spacer()
                    IconButton(symbol: "xmark", label: L("Fermer")) { dismiss() }
                }
                ZStack {
                    PaperSheet(color: game.paper, cornerRadius: 30, ear: 32, lift: 1.2)
                    VStack(spacing: 10) {
                        Image(systemName: game.symbol)
                            .font(.system(size: 50, weight: .bold))
                        Text(game.title)
                            .font(.paperTitle(34))
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                        Text(game.tagline)
                            .font(.system(.headline, design: .rounded, weight: .semibold))
                            .multilineTextAlignment(.center)
                            .opacity(0.75)
                        PostureBadge(posture: game.posture, players: game.players, dark: true)
                    }
                    .foregroundStyle(Paper.ink)
                    .padding(22)
                }
                .frame(minHeight: 250)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(game.howTo(duo: DuoSupport.apisAvailable).prefix(3).enumerated()), id: \.offset) { item in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: item.element.symbol)
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(Paper.ink.opacity(0.7))
                                .frame(width: 26)
                            Text(item.element.text)
                                .font(.system(.subheadline, design: .rounded, weight: .medium))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(16)
                .background(PaperSheet(color: Paper.sheet, cornerRadius: 20, lift: 0.6))

                if app.canTry(game) {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { app.startTrial(game) }
                    } label: {
                        Label(AppState.endlessGames.contains(game) ? L("Essayer gratuitement · 3 min") : L("Essayer gratuitement · 1 partie"),
                              systemImage: "play.fill")
                    }
                    .buttonStyle(ChunkyButtonStyle(color: Paper.ink, textColor: Paper.sheet, height: 60))
                } else {
                    Text(L("Tu as déjà utilisé ton essai gratuit de ce jeu."))
                        .font(.system(.footnote, design: .rounded, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                }

                if app.keys > 0 {
                    Button {
                        if app.unlock(game) {
                            SoundPlayer.shared.play(.vault, volume: 0.8)
                            Haptics.success()
                            onUnlocked()
                        }
                    } label: {
                        Label(app.keys > 1 ? L("Utiliser une clé (\(app.keys) en poche)") : L("Utiliser ma clé"), systemImage: "key.fill")
                    }
                    .buttonStyle(ChunkyButtonStyle(color: game.paper, textColor: Paper.ink, height: 60))
                } else {
                    VStack(spacing: 8) {
                        let left = app.gamesPerKey - app.keyProgress
                        Label(left > 1 ? L("Joue encore \(left) parties pour gagner une clé") : L("Joue encore 1 partie pour gagner une clé"), systemImage: "key.fill")
                            .font(.plie(16, weight: .bold))
                            .multilineTextAlignment(.center)
                        Text(L("N'importe quel jeu compte."))
                            .font(.system(.footnote, design: .rounded, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                    }
                    .padding(.vertical, 4)
                }

                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { app.showPass = true }
                } label: {
                    Label(store.pass.map { L("Tout débloquer · \($0.displayPrice)") } ?? L("Tout débloquer avec le Pass"), systemImage: "crown.fill")
                }
                .buttonStyle(ChunkyButtonStyle(color: Theme.gold.paperTone(), textColor: Paper.ink, height: 56))
            }
            .padding(22)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .paperScreen()
        .task {
            if store.pass == nil { await store.load() }
        }
    }
}

/// Avec une clé en poche : tous les jeux encore fermés, on choisit.
struct ChooseGameSheet: View {
    let onPick: (GameID) -> Void
    @Environment(AppState.self) private var app
    @Environment(StoreManager.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var locked: [GameID] { GameID.allCases.filter { !app.isUnlocked($0, hasPass: store.hasEverything) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Spacer()
                    IconButton(symbol: "xmark", label: L("Fermer")) { dismiss() }
                }
                Image(systemName: "key.fill")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(Paper.gold)
                Text(L("Quel jeu veux-tu ouvrir ?"))
                    .font(.paperTitle(28))
                    .multilineTextAlignment(.center)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(locked) { game in
                        GameCard(game: game, locked: false, isNew: false, progress: game.players) {
                            onPick(game)
                        } onHelp: {}
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .paperScreen()
    }
}

struct DailyBadge: View {
    var body: some View {
        Text(L("DU JOUR"))
            .font(.system(.caption, design: .rounded, weight: .black))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(Paper.gold))
            .foregroundStyle(Paper.ink)
            .accessibilityLabel(L("Jeu du jour, gratuit aujourd'hui"))
    }
}

struct NewBadge: View {
    var body: some View {
        Text(L("NOUVEAU"))
            .font(.system(.caption, design: .rounded, weight: .black))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(Paper.accent))
            .foregroundStyle(Paper.sheet)
            .accessibilityLabel(L("Nouveau jeu"))
    }
}

struct PostureBadge: View {
    let posture: Posture
    let players: String
    var dark = false

    var body: some View {
        HStack(spacing: 8) {
            PostureIcon(posture: posture, color: dark ? Paper.ink : .white, lineWidth: 2.4)
                .frame(width: 32, height: 22)
            VStack(alignment: .leading, spacing: 0) {
                Text(posture.label)
                    .font(.system(.caption, design: .rounded, weight: .heavy))
                Text(players)
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .opacity(0.75)
            }
        }
        .foregroundStyle(dark ? Paper.ink : .white)
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(Capsule().fill((dark ? Color.white : Color.black).opacity(dark ? 0.42 : 0.35)))
    }
}

/// Le grand symbole de la carte du jour, qui flotte doucement.
struct FloatingSymbol: View {
    let symbol: String
    let animate: Bool
    @State private var up = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 112, weight: .bold))
            .foregroundStyle(Paper.ink.opacity(0.13))
            .rotationEffect(.degrees(up ? -6 : 4))
            .offset(y: up ? -8 : 8)
            .onAppear {
                guard animate else { return }
                withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { up = true }
            }
            .accessibilityHidden(true)
    }
}

struct SettingsView: View {
    @Environment(AppState.self) private var app
    @Environment(StoreManager.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(L("Apparence")) {
                    Picker(L("Apparence"), selection: Binding(get: { app.appearance }, set: { app.setAppearance($0) })) {
                        Text(L("Auto")).tag(0)
                        Text(L("Clair")).tag(1)
                        Text(L("Sombre")).tag(2)
                    }
                    .pickerStyle(.segmented)
                    Text(L("Auto suit le mode clair ou sombre de l'iPhone. Les jeux restent toujours dans la nuit."))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                }
                Section(L("Ressenti")) {
                    Toggle(L("Musique"), isOn: Binding(get: { app.musicOn }, set: { app.setMusic($0) }))
                    Toggle(L("Sons"), isOn: Binding(get: { app.soundOn }, set: { app.setSound($0) }))
                    Toggle(L("Vibrations"), isOn: Binding(get: { app.hapticsOn }, set: { app.setHaptics($0) }))
                }
                if store.isTestBuild && !BuildFlags.paidApp {
                    Section(L("Version de test")) {
                        Label(L("Testeur : tous les jeux et tous les niveaux sont offerts."), systemImage: "gift.fill")
                        Toggle(L("Voir l'app comme un nouveau joueur"), isOn: Binding(get: { store.simulateFree }, set: { store.setSimulateFree($0) }))
                        Text(L("Pour voir les cadenas, les clés et le Pass, comme quelqu'un qui vient d'installer l'app."))
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.muted)
                    }
                }
                if !BuildFlags.paidApp {
                Section(L("Pass Origamo")) {
                    if store.hasEverything {
                        Label(store.ownsPass ? L("Tout est débloqué") : L("Offert aux testeurs"), systemImage: "checkmark.seal.fill")
                    } else {
                        Button(L("Voir le Pass")) {
                            dismiss()
                            app.showPass = true
                        }
                    }
                    Button(L("Restaurer mes achats")) {
                        Task { await store.restore() }
                    }
                    if let message = store.message {
                        Text(message).foregroundStyle(Theme.muted)
                    }
                }
                }
                Section(L("iPhone Duo")) {
                    Text(DuoSupport.apisAvailable
                         ? L("Sur iPhone Duo, LA BOÎTE et CROCO commencent fermés : il faut ouvrir le Duo pour jouer. COUP D'ŒIL, BOMBE, PLIOU et LUCIOLE passent d'un écran à l'autre ; DESSINE-MOI, BONNETEAU et MOTS INTERDITS montrent le jeu sur l'écran extérieur, face aux autres joueurs ; dans CHIFOUMI, CALCUL AUX DOIGTS et PAS DE SOURIRE !, la personne en face joue avec ses mains ou son visage, devant la caméra. RAYON et BASCULE se jouent avec la charnière ; FILET, ÉCOLE, PIANO, PUISSANCE 4 et CASSE-BRIQUES plié en L ; AIR HOCKEY, BILLARD, ÉCHECS, DAMES, MORPION et DUELS à plat ; FERME se joue fermé. Chaque jeu a son mode d'emploi : touche « ? ».")
                         : L("Cet iPhone n'a pas de charnière : tous les jeux se jouent au doigt. Chaque jeu a son mode d'emploi : touche « ? »."))
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.muted)
                }
                Section("Langue · Language") {
                    Picker("Langue · Language", selection: Binding(get: { Lang.shared.choice }, set: { Lang.shared.choice = $0 })) {
                        ForEach(Lang.Choice.allCases) { c in
                            Text(verbatim: c.nativeName).tag(c)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section(L("Vie privée")) {
                    Text(L("Dans 1, 2, 3… Soleil !, DESSINE-MOI, BONNETEAU, MOTS INTERDITS, CHIFOUMI, CALCUL AUX DOIGTS et PAS DE SOURIRE !, la caméra sert, directement sur le téléphone, à repérer les mouvements, à lire une main ou un sourire, à prendre en photo ceux qui devinent, ou simplement à allumer l'écran extérieur. Les photos restent dans l'app le temps de la partie, et ne sont partagées que si tu le choisis. Quand ton jardin de FERME est complet, l'app envoie un seul message anonyme pour compter l'arbre à planter : rien ne permet de savoir qui tu es."))
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.muted)
                }
            }
            .scrollContentBackground(.hidden)
            .background(PaperBackdrop())
            .navigationTitle(L("Réglages"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("OK")) { dismiss() }
                }
            }
        }
        .tint(Paper.accent)
        .paperScheme()
    }
}

struct PassView: View {
    @Environment(StoreManager.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                HStack {
                    Spacer()
                    IconButton(symbol: "xmark", label: L("Fermer")) { dismiss() }
                }
                WinIcon(systemName: "crown.fill", color: Theme.gold.paperTone())
                Text(L("Pass Origamo"))
                    .font(.paperTitle(38))
                Text(L("Tous les jeux et tous les niveaux. Un seul achat, sans abonnement ni publicité."))
                    .font(.plie(17, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 14) {
                    benefit("lock.open.fill", Paper.gold, L("Tous les jeux, tout de suite"), L("Plus besoin de clés : les \(GameID.allCases.count - AppState.starterGames.count) jeux à débloquer s'ouvrent d'un coup."))
                    benefit("bolt.fill", Theme.duels, L("DUELS : 8 mini-duels de plus"), L("Pierre-feuille-ciseaux, nerfs d'acier, cercle parfait, ballon, l'intrus…"))
                    benefit("light.beacon.max.fill", Theme.laser, L("RAYON : \(RayonLevel.all.count - AppState.freeRayonLevels) niveaux de plus"), L("Miroirs pivotants, labyrinthes et miroirs jumeaux."))
                    benefit("square.grid.3x2.fill", Theme.briques, L("CASSE-BRIQUES : \(BriquesLevel.count - AppState.freeBriquesLevels) niveaux de plus"), L("Briques blindées, murs d'acier et balle plus rapide."))
                    benefit("shippingbox.fill", Theme.boite, L("LA BOÎTE : \(BoiteLevel.count - AppState.freeBoiteLevels) boîtes de plus"), L("Décodeurs géants, motifs en miroir et codes à l'envers."))
                    benefit("arrow.up.right.circle.fill", Theme.bascule, L("BASCULE : \(BasculeLevel.all.count - AppState.freeBasculeLevels) niveaux de plus"), L("Le vent, puis les ressorts."))
                    benefit("figure.table.tennis", Theme.filet, L("FILET : le niveau Champion"), L("Un adversaire qui smashe et vise loin de ta raquette."))
                    benefit("crown.fill", Theme.chess, L("ÉCHECS et DAMES : l'ordinateur Difficile"), L("Un adversaire qui calcule plusieurs coups à l'avance."))
                    benefit("leaf.fill", Theme.ferme, L("FERME : toutes les plantes"), L("Tulipe, lavande, bonsaï, cerisier, rose, et les séances de 45 à 90 minutes."))
                    benefit("sparkles", Theme.sun, L("Les prochains jeux et niveaux"), L("Tout ce qui sortira plus tard est inclus."))
                }
                .padding(18)
                .background(PaperSheet(color: Paper.sheet, cornerRadius: 22, ear: 22, lift: 0.8))

                if store.hasEverything {
                    Label(L("Déjà débloqué, merci !"), systemImage: "checkmark.seal.fill")
                        .font(.plie(18, weight: .bold))
                        .foregroundStyle(Theme.go)
                } else {
                    Button {
                        Task { await store.buyPass() }
                    } label: {
                        if store.isPurchasing {
                            ProgressView().tint(Paper.ink)
                        } else if let pass = store.pass {
                            Text(L("Tout débloquer pour \(pass.displayPrice)"))
                        } else {
                            Text(store.isLoading ? L("Chargement…") : L("Indisponible pour le moment"))
                        }
                    }
                    .buttonStyle(ChunkyButtonStyle(color: Theme.gold.paperTone(), textColor: Paper.ink, height: 62))
                    .disabled(store.pass == nil || store.isPurchasing)
                }

                Button(L("Restaurer mes achats")) {
                    Task { await store.restore() }
                }
                .buttonStyle(GhostButtonStyle())

                if let message = store.message {
                    Text(message)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(22)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .paperScreen()
        .task {
            if store.pass == nil { await store.load() }
        }
    }

    private func benefit(_ symbol: String, _ color: Color, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(color.paperTone(saturation: 0.95, brightness: 0.8))
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.plie(16, weight: .bold))
                Text(detail)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Bouton qui s'enfonce légèrement quand on appuie.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .brightness(configuration.isPressed ? 0.05 : 0)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
