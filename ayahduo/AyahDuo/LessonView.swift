import SwiftUI

// La séance, en quatre temps : écouter le verset, le répéter mot à mot, s'enregistrer, puis un parent écoute et
// donne l'étoile. Aucune correction automatique : le parent est le juge. « Encore une fois » ne retire rien, le
// morceau revient simplement. Tout se fait sans lire : une voix dit la consigne, les boutons sont des images.
//
// L'écran est celui d'un jeu : en haut, une barre qui se remplit ; la petite lanterne dit la consigne ; le verset est
// sur son tableau ; en bas, un gros bouton pour avancer. Le tour du parent se passe sur un fond plus calme, et une
// lanterne du Ramadan s'allume sur la nuit.

struct LessonView: View {
    enum Outcome: Equatable {
        case star, again, later
    }

    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(Sound.self) private var sound
    @Environment(Recorder.self) private var recorder
    @Environment(Recitations.self) private var recitations
    @Environment(\.screen) private var screen

    let plan: LessonPlan

    @State private var step = LessonStep.listen
    /// Le verset du morceau où l'on est.
    @State private var index = 0
    /// Le mot mis en lumière pendant qu'il se fait entendre.
    @State private var word: Int?
    /// Pendant une révision : le verset qui se fait entendre.
    @State private var reciting: Int?
    /// L'enregistrement en cours, pas encore confirmé.
    @State private var take: Clip?
    @State private var taken = false
    /// L'enregistrement confirmé, qui attend le parent.
    @State private var clip: Clip?
    @State private var outcome: Outcome?
    @State private var began = Date()
    @State private var run = 0
    @State private var hidden = false
    @State private var offline = false
    @State private var asking = false
    @State private var ready = false
    @State private var litNow = false
    /// La lanterne de cette séance vient de faire gagner un badge du Ramadan.
    @State private var badgeWon = false
    @State private var spoken: Set<String> = []

    private var surah: Surah? { store.surah(plan.portion.surah) }
    private var verses: [Verse] { store.library.verses(plan.portion) }
    private var verse: Verse? { verses.indices.contains(index) ? verses[index] : verses.first }
    private var night: Bool { step == .done && plan.lantern != nil && outcome != .again }
    /// Le tour du parent se passe sur un fond calme ; tout le reste, sur le blanc de l'enfant.
    private var onSnow: Bool { step == .parent }
    /// L'enfant qui récite.
    private var learner: Child? { store.state.kids.first { $0.id == plan.child } }

    var body: some View {
        ZStack {
            backdrop
            VStack(spacing: 0) {
                // La fin de la séance est une fête : elle prend tout l'écran, sans barre.
                if step != .done { topBar }
                if offline { offlineNote }
                content
            }
            // Sur un iPad, la séance est agrandie d'un bloc ; le fond, lui, va jusqu'aux bords.
            .zoomed()
            if asking {
                ParentGate(reason: tr("A grown-up gives the star", "C'est un adulte qui donne l'étoile")) {
                    asking = false
                    give(.star)
                } cancel: {
                    asking = false
                }
                .transition(.opacity)
            }
        }
        .onAppear(perform: setup)
        .onDisappear(perform: leave)
        .task(id: "\(step)-\(index)-\(run)-\(ready)") { await perform() }
        .task { await recitations.prepare(Recitation.all(verses, surah: plan.portion.surah)) }
        .onChange(of: recorder.recording) { _, on in
            // L'enregistrement s'est arrêté tout seul (deux minutes).
            if !on, take != nil, !taken { finishTake(recorder.seconds) }
        }
        .animation(.smooth(duration: 0.35), value: step)
        .animation(.smooth(duration: 0.25), value: index)
        // L'heure en haut de l'écran : sombre sur le blanc, blanche sur la nuit d'une lanterne.
        .preferredColorScheme(night ? .dark : .light)
    }

    /// Le fond : le blanc de l'enfant, le fond calme du parent, la nuit quand une lanterne vient de s'allumer.
    @ViewBuilder
    private var backdrop: some View {
        if night {
            NightSky(moon: false)
        } else {
            (onSnow ? Look.snow : Look.white).ignoresSafeArea()
        }
    }

    // MARK: Le haut de l'écran

    /// Où l'on en est : écouter, mot à mot, réciter, le parent. Une révision n'a pas de mot à mot.
    private var stage: (at: Int, of: Int) {
        let at: Int
        switch step {
        case .listen, .recall: at = 0
        case .words: at = 1
        case .record: at = plan.review ? 1 : 2
        case .parent: at = plan.review ? 2 : 3
        case .done: at = plan.review ? 3 : 4
        }
        return (at, plan.review ? 3 : 4)
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            IconTile(icon: "xmark", label: tr("Close", "Fermer"), size: 40, glaze: .ghost) {
                nav.lesson = nil
            }
            ProgressTrack(value: Double(stage.at) / Double(stage.of))
        }
        .besideCamera(20)
        .padding(.leading, 12)
        .padding(.top, 8)
        .padding(.bottom, 4)
        // Sur un grand écran debout, la barre reste au-dessus de la colonne, pas d'un bord à l'autre.
        .frame(maxWidth: screen.book ? .infinity : 640)
        .frame(maxWidth: .infinity)
    }

    private var offlineNote: some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi.slash").font(.system(size: 14, weight: .bold))
            Text(tr("No connection: the recitation can't play. You can still read and recite.", "Pas de connexion : la récitation ne peut pas jouer. On peut quand même lire et réciter."))
                .font(Look.font(13, .semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.white)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.coral))
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .column()
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .listen: listenStep
        case .words: wordsStep
        case .recall: recallStep
        case .record: recordStep
        case .parent: parentStep
        case .done: doneStep
        }
    }

    // MARK: Les pièces communes aux temps de la séance

    /// Le titre du temps où l'on est ; au-dessus, en petites capitales, le verset où l'on en est.
    private func header(_ text: String, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let note {
                Text(note.uppercased()).font(Look.caps(13)).tracking(0.9).foregroundStyle(Look.ash).lineLimit(1)
            }
            Text(text)
                .font(Look.display(27))
                .foregroundStyle(Look.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    /// « Verset 1 sur 3 », quand le morceau en compte plusieurs.
    private var verseNote: String? {
        guard verses.count > 1 else { return nil }
        let at = index + 1, of = verses.count
        return tr("Verse \(at) of \(of)", "Verset \(at) sur \(of)")
    }

    /// La petite lanterne dit la consigne, dans sa bulle. En livre ouvert elle a une page pour elle : elle est grande,
    /// sa bulle au-dessus d'elle.
    @ViewBuilder
    private func guide(_ text: String) -> some View {
        if screen.book {
            VStack(spacing: 6) {
                Speech(tail: .bottom) {
                    Text(text)
                        .font(Look.font(19, .bold))
                        .foregroundStyle(Look.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Mascot(hue: .sky, pose: .wave).frame(width: screen.short ? 150 : 200)
            }
            .frame(maxWidth: .infinity)
        } else {
            HStack(alignment: .bottom, spacing: 8) {
                Mascot(hue: .sky).frame(width: 74)
                Speech {
                    Text(text)
                        .font(Look.font(16, .bold))
                        .foregroundStyle(Look.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.bottom, 20)
            }
        }
    }

    /// La taille des lettres sur le tableau : un verset long s'écrit plus petit.
    private func boardSize(_ verse: Verse) -> CGFloat {
        let n = verse.words.count
        return n > 14 ? 28 : n > 7 ? 34 : 42
    }

    /// La taille d'un mot sur sa tuile.
    private func wordSize(_ verse: Verse) -> CGFloat {
        let n = verse.words.count
        return n > 12 ? 26 : n > 6 ? 30 : 34
    }

    /// Sous le verset, pour le parent : la translittération, puis le sens.
    private func gloss(_ verse: Verse) -> some View {
        VStack(spacing: 6) {
            Text(verse.tl).font(Look.font(17, .bold)).foregroundStyle(Look.ash)
            Text(verse.meaning(Lang.app)).font(Look.font(16, .medium)).foregroundStyle(Look.ink)
            if let note = verse.note(Lang.app) {
                Text(note).font(Look.font(12, .regular)).foregroundStyle(Look.ash)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
    }

    /// Le bas de l'écran : un bouton carré pour réécouter, un grand pour avancer.
    private func footer<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 12) { content() }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 14)
    }

    // MARK: Écouter

    private var listenStep: some View {
        Spread {
            header(tr("Listen", "Écoute"), note: verseNote)
        } lead: {
            guide(Prompt.listen.text)
        } main: {
            if let verse {
                Board {
                    VStack(spacing: 6) {
                        BoardTop(number: verse.n, playing: sound.playing == "v\(verse.n)")
                        Spacer(minLength: 0)
                        if index == 0, plan.portion.from == 1, let opening = surah?.basmala {
                            BasmalaLine(text: opening, color: Look.ash) { Task { await playVerse(1, 1) } }
                        }
                        ArabicText(text: verse.ar, size: boardSize(verse), color: Look.ink)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 190)
                }
                .contentShape(Rectangle())
                .onTapGesture { run += 1 }
                gloss(verse)
            }
        } foot: {
            footer {
                IconTile(icon: "speaker.wave.2.fill", label: tr("Listen again", "Réécouter"), size: 60, glaze: .sky) { run += 1 }
                Button(action: next) {
                    HStack(spacing: 10) {
                        Text(tr("Next", "Suivant"))
                        Image(systemName: "arrow.right").font(.system(size: 17, weight: .heavy))
                    }
                }
                .buttonStyle(Tile(glaze: .gold))
            }
        }
    }

    // MARK: Mot à mot

    private var wordsStep: some View {
        Spread {
            header(tr("Repeat each word", "Répète chaque mot"), note: verseNote)
        } lead: {
            guide(tr("Touch a word to hear it again.", "Touche un mot pour le réentendre."))
        } main: {
            if let verse {
                // Chaque mot sur sa tuile ; celui qui se fait entendre s'allume en or.
                Flow(spacing: 8, rightToLeft: true) {
                    ForEach(Array(verse.words.enumerated()), id: \.offset) { i, text in
                        Button {
                            Feel.tick()
                            Task { await playWord(verse.n, i, alone: true) }
                        } label: {
                            WordTile(text: text, size: wordSize(verse), on: word == i, said: (word ?? -1) > i)
                        }
                        .buttonStyle(Press())
                        .accessibilityLabel(tr("Word \(i + 1)", "Mot \(i + 1)"))
                    }
                }
                .padding(.vertical, 4)
                gloss(verse)
            }
        } foot: {
            footer {
                IconTile(icon: "arrow.counterclockwise", label: tr("Again", "Recommencer"), size: 60, glaze: .sky) { run += 1 }
                Button(action: next) {
                    HStack(spacing: 10) {
                        Text(tr("Next", "Suivant"))
                        Image(systemName: "arrow.right").font(.system(size: 17, weight: .heavy))
                    }
                }
                .buttonStyle(Tile(glaze: .gold))
            }
        }
    }

    // MARK: Réviser : la sourate entière

    private var recallStep: some View {
        ScrollViewReader { proxy in
            Spread {
                header(surah?.name ?? "")
            } lead: {
                guide(Prompt.review.text)
            } main: {
                Board(padding: 10) {
                    VStack(spacing: 2) {
                        if let opening = surah?.basmala {
                            BasmalaLine(text: opening, color: Look.ash) { Task { await playVerse(1, 1) } }
                        }
                        ForEach(verses) { verse in
                            BoardVerse(verse: verse, lit: reciting == verse.n)
                                .contentShape(Rectangle())
                                .onTapGesture { Task { await playVerse(plan.portion.surah, verse.n) } }
                                .accessibilityElement(children: .combine)
                                .accessibilityAddTraits(.isButton)
                                .id(verse.n)
                        }
                    }
                }
            } foot: {
                footer {
                    IconTile(icon: reciting == nil ? "speaker.wave.2.fill" : "stop.fill", label: tr("Listen to the whole surah", "Écouter toute la sourate"),
                             size: 60, glaze: .sky) {
                        if reciting == nil { run += 1 } else { sound.stop() }
                    }
                    Button(action: next) {
                        HStack(spacing: 10) {
                            Image(systemName: "mic.fill").font(.system(size: 17, weight: .bold))
                            Text(tr("I'm ready", "Je suis prêt"))
                        }
                    }
                    .buttonStyle(Tile(glaze: .gold))
                }
            }
            .onChange(of: reciting) { _, n in
                if let n { withAnimation { proxy.scrollTo(n, anchor: .center) } }
            }
        }
    }

    // MARK: S'enregistrer

    private var recordStep: some View {
        Spread(spacing: 0) {
            header(tr("Your turn to recite", "À toi de réciter"))
        } lead: {
            HStack {
                Spacer()
                Button {
                    hidden.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: hidden ? "eye.fill" : "eye.slash.fill").font(.system(size: 14, weight: .heavy))
                        Text(hidden ? tr("Show the text", "Montrer le texte") : tr("By heart", "Par cœur"))
                    }
                }
                .buttonStyle(Quiet())
                .padding(.trailing, -10)
            }
            Board(padding: 10) {
                if hidden {
                    // Par cœur : le tableau est effacé.
                    Image(systemName: "eye.slash.fill")
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(Look.line)
                        .frame(maxWidth: .infinity)
                        .frame(height: 170)
                        .accessibilityHidden(true)
                } else {
                    VStack(spacing: 2) {
                        if plan.portion.from == 1, let opening = surah?.basmala {
                            ArabicText(text: opening, size: 22, color: Look.ash)
                        }
                        ForEach(verses) { verse in
                            BoardVerse(verse: verse, lit: false, plain: true)
                        }
                    }
                }
            }
        } main: {
            // En livre ouvert, la page de droite est celle de l'enfant : sa lanterne l'écoute.
            if screen.book {
                Mascot(hue: .coral, eyes: recorder.recording ? .happy : .open).frame(width: screen.short ? 120 : 170)
            }
        } foot: {
            recordControls
                .padding(.horizontal, 20)
                .padding(.bottom, 14)
        }
    }

    /// Les hauteurs des barres de niveau, toujours les mêmes : la voix les fait monter et descendre ensemble.
    private static let wave: [Double] = [14, 26, 40, 22, 52, 34, 18, 44, 28, 12, 36, 48, 20, 30, 16]

    /// Le bouton rond de l'enregistrement : corail, sur son chant.
    private func recordFace<Mark: View>(@ViewBuilder _ mark: () -> Mark) -> some View {
        ZStack {
            Circle().fill(Look.coralDeep).offset(y: 8)
            Circle().fill(Look.coral)
            mark()
        }
        .frame(width: 96, height: 96)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var recordControls: some View {
        if recorder.access == .denied {
            VStack(spacing: 12) {
                Text(tr("The microphone is off for \(Brand.name). Recite out loud to your parent. (A parent can turn it on in the Settings app.)",
                        "Le micro est coupé pour \(Brand.name). Récite à voix haute devant ton parent. (Un parent peut l'activer dans l'appli Réglages.)"))
                    .font(Look.font(14, .medium)).foregroundStyle(Look.ash).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Button(tr("I recited", "J'ai récité")) { confirmLive() }.buttonStyle(Tile(glaze: .gold))
            }
        } else if recorder.recording {
            VStack(spacing: 8) {
                HStack(spacing: 5) {
                    ForEach(Self.wave.indices, id: \.self) { i in
                        Capsule()
                            .fill(Look.coral)
                            .frame(width: 6, height: CGFloat(max(6, Self.wave[i] * (0.3 + 0.7 * recorder.level))))
                    }
                }
                .frame(height: 56)
                .animation(.linear(duration: 0.08), value: recorder.level)
                .accessibilityHidden(true)
                Text(Say.clock(recorder.seconds)).font(Look.font(20, .black)).monospacedDigit().foregroundStyle(Look.coralDeep)
                Button {
                    finishTake(recorder.stop())
                } label: {
                    recordFace {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white).frame(width: 30, height: 30)
                    }
                }
                .buttonStyle(Press())
                .accessibilityLabel(tr("Stop", "Arrêter"))
            }
        } else if let take, taken {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    IconTile(icon: sound.playing == "take" ? "stop.fill" : "play.fill", label: tr("Listen to yourself", "Te réécouter"), size: 60, glaze: .sky) {
                        if sound.playing == "take" { sound.stop() } else { Task { await sound.play(Tapes.url(take), tag: "take") } }
                    }
                    IconTile(icon: "arrow.counterclockwise", label: tr("Record again", "Recommencer"), size: 60, glaze: .white) { retake() }
                    Text(Say.clock(take.seconds)).font(Look.font(18, .bold)).monospacedDigit().foregroundStyle(Look.ash)
                    Spacer(minLength: 0)
                }
                Button {
                    confirm(take)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark").font(.system(size: 17, weight: .heavy))
                        Text(tr("That's the one!", "C'est la bonne !"))
                    }
                }
                .buttonStyle(Tile(glaze: .gold))
            }
        } else {
            VStack(spacing: 6) {
                Button(action: record) {
                    recordFace {
                        Image(systemName: "mic.fill").font(.system(size: 38, weight: .bold)).foregroundStyle(Color.white)
                    }
                }
                .buttonStyle(Press())
                .accessibilityLabel(tr("Record", "Enregistrer"))
                Text(tr("Press, then recite", "Appuie, puis récite")).font(Look.font(17, .bold)).foregroundStyle(Look.ink).padding(.top, 4)
                Button(tr("Recite without recording", "Réciter sans s'enregistrer")) { confirmLive() }
                    .buttonStyle(Quiet(color: Look.ash))
            }
        }
    }

    // MARK: Le parent

    private var parentStep: some View {
        Spread {
            header(tr("Now a grown-up listens", "Au tour du parent d'écouter"))
        } lead: {
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        if let learner {
                            EmblemView(emblem: learner.emblem, tint: learner.tint, size: 48)
                        } else {
                            CompanionBadge(size: 48)
                        }
                        Text(store.label(plan.portion)).font(Look.font(19, .heavy)).foregroundStyle(Look.ink).lineLimit(2).minimumScaleFactor(0.7)
                    }
                    if let clip, Tapes.has(clip) || Launch.shot != nil {
                        Button {
                            if sound.playing == "clip" { sound.stop() } else { Task { await sound.play(Tapes.url(clip), tag: "clip") } }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: sound.playing == "clip" ? "stop.fill" : "play.fill").font(.system(size: 15, weight: .bold))
                                Text(tr("Listen", "Écouter") + " · " + Say.clock(clip.seconds))
                            }
                        }
                        .buttonStyle(Tile(glaze: .sky, height: 52))
                    } else {
                        Text(tr("Recited out loud, without a recording.", "Récité à voix haute, sans enregistrement."))
                            .font(Look.font(15, .medium)).foregroundStyle(Look.ash)
                    }
                }
            }
        } main: {
            if screen.book { Duo(size: screen.short ? 110 : 150) }
            Text(tr("You are the judge. A star says “well recited”. “Once more” loses nothing: the verses simply come back.",
                    "Vous êtes le juge. L'étoile dit « bien récité ». « Encore une fois » ne retire rien : les versets reviennent simplement."))
                .font(Look.font(15, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(screen.book ? .center : .leading)
                .frame(maxWidth: .infinity, alignment: screen.book ? .center : .leading)
                .padding(.horizontal, 4)
        } foot: {
            VStack(spacing: 4) {
                if store.state.settings.gateStar {
                    Button {
                        asking = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "star.fill").font(.system(size: 17, weight: .bold))
                            Text(tr("Give the star", "Donner l'étoile"))
                        }
                    }
                    .buttonStyle(Tile(glaze: .gold))
                } else {
                    HoldButton(title: tr("Hold to give the star", "Maintenir pour donner l'étoile"), icon: "star.fill") { give(.star) }
                }
                HStack(spacing: 10) {
                    Button(tr("Once more", "Encore une fois")) { give(.again) }.buttonStyle(Quiet())
                    Button(tr("Later", "Plus tard")) { give(.later) }.buttonStyle(Quiet(color: Look.ash))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
        }
    }

    // MARK: La fin

    private var doneStep: some View {
        Spread(spacing: 14, inset: 24) {
            EmptyView()
        } lead: {
            doneArt
        } main: {
            doneText
        } foot: {
            VStack(spacing: 4) {
                if outcome == .again {
                    Button(tr("Try again now", "Réessayer maintenant")) { restart() }.buttonStyle(Tile(glaze: .gold))
                    Button(tr("Later", "Plus tard")) { nav.lesson = nil }.buttonStyle(Quiet(color: Look.ash))
                } else {
                    Button(tr("Done", "Terminé")) {
                        Fx.tap.play()
                        nav.lesson = nil
                    }
                    .buttonStyle(Tile(glaze: .gold))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
        .background {
            if outcome == .star, !night { Confetti(running: litNow) }
        }
    }

    /// L'image de la fin : la lanterne du jour qui s'allume, ou les deux lanternes. En livre ouvert, elle a sa page.
    @ViewBuilder
    private var doneArt: some View {
        let top: CGFloat = screen.book ? 0 : (screen.short ? 18 : 48)
        if let day = plan.lantern, outcome != .again {
            ZStack {
                StarBurst(running: litNow, color: Look.gold).frame(width: 260, height: 260)
                LanternView(lit: litNow, number: day).frame(height: 200)
            }
            .padding(.top, screen.book ? 0 : 10)
        } else if outcome == .again {
            Duo(pose: .wave, size: 140)
                .padding(.top, top)
                .padding(.bottom, 6)
        } else {
            // Les deux lanternes fêtent l'étoile ; sans étoile encore, elles saluent.
            Duo(pose: outcome == .star ? .cheer : .wave, eyes: .happy, glow: outcome == .star, size: 158)
                .scaleEffect(litNow ? 1 : 0.7, anchor: .bottom)
                .padding(.top, top)
                .padding(.bottom, 6)
        }
    }

    /// Les mots de la fin, sous l'image (ou sur la page d'en face).
    @ViewBuilder
    private var doneText: some View {
        if let day = plan.lantern, outcome != .again {
            Text(tr("Lantern \(day) is lit!", "La lanterne \(day) est allumée !")).font(Look.display(32)).foregroundStyle(Color.white).multilineTextAlignment(.center)
            if outcome == .star { starLine } else { laterLine }
            VStack(alignment: .leading, spacing: 8) {
                Eyebrow(text: tr("Today's good deed", "La bonne action du jour"), color: Look.gold)
                Text(Ramadan.deed(day)).font(Look.font(18, .bold)).foregroundStyle(Color.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.nightLift))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Look.nightLine, lineWidth: 2))
            .padding(.top, 6)
        } else if outcome == .again {
            againNote
        } else {
            Text(tr("Well done!", "Bravo !")).font(Look.display(38)).foregroundStyle(outcome == .star ? Look.goldDeep : Look.ink)
            if outcome == .star { starLine } else { laterLine }
            if outcome == .star { stats.padding(.top, 10) }
        }
    }

    /// Trois chiffres, une fois l'étoile donnée : les étoiles de l'enfant, où en est la sourate, ses jours de la semaine.
    private var stats: some View {
        let total = surah?.verses.count ?? 0
        // Pour une capture d'écran, l'étoile n'est pas écrite : le morceau compte comme il compterait en vrai.
        let got = min(total, max(store.state.stars(plan.portion.surah, plan.child), Launch.shot != nil ? plan.portion.count : 0))
        return HStack(spacing: 12) {
            StatTile(title: tr("Stars", "Étoiles"), value: String(store.state.track(plan.child).stars), icon: "star.fill", hue: .gold)
            if total > 0 {
                StatTile(title: tr("Verses", "Versets"), value: "\(got) / \(total)", icon: nil, hue: .sky)
            }
            StatTile(title: tr("Week", "Semaine"), value: String(store.week(plan.child).filter { $0 }.count), icon: "flame.fill", hue: .coral)
        }
    }

    /// « Encore une fois » : rien n'est perdu, on réécoute et on récite de nouveau.
    private var againNote: some View {
        VStack(spacing: 12) {
            Text(tr("Once more, together", "Encore une fois, ensemble")).font(Look.display(32)).foregroundStyle(Look.ink)
            Text(tr("That's how we learn. Listen again, then recite.", "C'est comme ça qu'on apprend. On réécoute, puis on récite."))
                .font(Look.font(17, .medium)).foregroundStyle(Look.ash)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    private var starLine: some View {
        HStack(spacing: 8) {
            Image(systemName: "star.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(Look.gold)
            Text(count(plan.portion.count, "star", "étoile") + " · " + store.label(plan.portion))
                .font(Look.font(17, .bold))
                .foregroundStyle(night ? Look.nightText : Look.ash)
        }
        .multilineTextAlignment(.center)
    }

    private var laterLine: some View {
        Text(clip == nil || outcome == nil ? tr("See you tomorrow!", "À demain !")
             : tr("It's saved. A parent will listen later and give the star.", "C'est enregistré. Un parent écoutera plus tard et donnera l'étoile."))
            .font(Look.font(17, .bold))
            .foregroundStyle(night ? Look.nightText : Look.ash)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Ce qui se passe

    private func setup() {
        began = Date()
        step = plan.review ? .recall : .listen
        if recorder.recording { recorder.stop() }
        // Pour une capture d'écran : l'étape demandée, avec un enregistrement d'exemple.
        if Launch.shot != nil, let wanted = nav.lessonStep {
            step = wanted
            if wanted == .words { word = 1 }
            if wanted == .parent || wanted == .done {
                var demo = Clip()
                demo.id = "demo-clip"
                demo.child = plan.child
                demo.surah = plan.portion.surah
                demo.from = plan.portion.from
                demo.to = plan.portion.to
                demo.seconds = 21
                clip = demo
                outcome = wanted == .done ? (nav.lessonOutcome ?? .star) : nil
                litNow = wanted == .done
            }
        }
        ready = true
    }

    private func leave() {
        sound.stop()
        Voice.shared.stop()
        if recorder.recording { recorder.stop() }
        // Un enregistrement pas confirmé n'est pas gardé.
        if let take, clip?.id != take.id { Tapes.drop(take) }
        let seconds = min(Int(Date().timeIntervalSince(began)), 30 * 60)
        if Launch.shot == nil { store.update { $0.practiced(seconds, child: plan.child, Clock.now) } }
    }

    /// Dit une consigne une seule fois par séance.
    private func say(_ prompt: Prompt) async {
        guard !spoken.contains(prompt.rawValue) else { return }
        spoken.insert(prompt.rawValue)
        await Voice.shared.say(prompt)
    }

    /// Ce que l'étape fait entendre toute seule.
    private func perform() async {
        guard ready, Launch.shot == nil else { return }
        switch step {
        case .listen:
            guard let verse else { return }
            await say(.listen)
            if Task.isCancelled { return }
            await playVerse(plan.portion.surah, verse.n)
        case .words:
            guard let verse else { return }
            await say(.words)
            for i in verse.words.indices {
                if Task.isCancelled { return }
                guard await playWord(verse.n, i, alone: false) else { return }
                // Le temps de répéter le mot.
                try? await Task.sleep(for: .seconds(1.3))
            }
            if !Task.isCancelled { word = nil }
        case .recall:
            if run == 0 {
                await say(.review)
                return
            }
            for verse in verses {
                if Task.isCancelled { break }
                reciting = verse.n
                let url = await Recitations.fetch(Recitation.verse(plan.portion.surah, verse.n), Recitation.verseFile(plan.portion.surah, verse.n))
                if url == nil { offline = true }
                guard !Task.isCancelled, await sound.play(url, tag: "v\(verse.n)") else { break }
            }
            reciting = nil
        case .record:
            await say(.record)
        case .parent:
            await say(.parent)
        case .done:
            try? await Task.sleep(for: .seconds(0.35))
            withAnimation(.spring(duration: 0.7, bounce: 0.35)) { litNow = true }
            // Le bruitage d'abord, la voix ensuite (elle attend qu'il soit fini).
            Sound.listenMode()
            if outcome == .again {
                Fx.again.play()
                await say(.again)
            } else {
                Feel.success()
                let fx: Fx = plan.lantern != nil ? (badgeWon ? .badge : .lantern) : (outcome == .star ? .star : .cheer)
                fx.play()
                await say(plan.lantern != nil ? .lantern : .bravo)
            }
        }
    }

    @discardableResult
    private func playVerse(_ surah: Int, _ n: Int) async -> Bool {
        let url = await Recitations.fetch(Recitation.verse(surah, n), Recitation.verseFile(surah, n))
        if url == nil, Launch.shot == nil { offline = true }
        if Task.isCancelled { return false }
        if url != nil { offline = false }
        return await sound.play(url, tag: "v\(n)")
    }

    /// Fait entendre un mot, mis en lumière. `alone` : l'enfant a appuyé dessus.
    @discardableResult
    private func playWord(_ verse: Int, _ i: Int, alone: Bool) async -> Bool {
        let s = plan.portion.surah
        let url = await Recitations.fetch(Recitation.word(s, verse, i + 1), Recitation.wordFile(s, verse, i + 1))
        if url == nil, Launch.shot == nil { offline = true }
        if !alone, Task.isCancelled { return false }
        word = i
        let ok = await sound.play(url, tag: "w\(i)")
        if alone, ok { word = nil }
        return ok
    }

    private func next() {
        Feel.press()
        sound.stop()
        Voice.shared.stop()
        Fx.step.play()
        let now = Clock.now
        switch step {
        case .listen:
            if let verse { store.update { $0.heard("\(plan.portion.surah):\(verse.n)", child: plan.child, now) } }
            word = nil
            step = .words
        case .words:
            if let verse { store.update { $0.said("\(plan.portion.surah):\(verse.n)", child: plan.child, now) } }
            word = nil
            if index + 1 < verses.count {
                index += 1
                step = .listen
            } else {
                step = .record
            }
        case .recall:
            reciting = nil
            step = .record
        default:
            break
        }
        run = 0
    }

    private func record() {
        Feel.press()
        sound.stop()
        Voice.shared.stop()
        if recorder.access == .unknown {
            recorder.ask { ok in if ok { beginTake() } }
        } else {
            beginTake()
        }
    }

    private func beginTake() {
        if let take { Tapes.drop(take) }
        var c = Clip()
        c.id = UUID().uuidString
        c.child = plan.child
        c.surah = plan.portion.surah
        c.from = plan.portion.from
        c.to = plan.portion.to
        c.at = Clock.now
        c.device = store.state.device
        c.review = plan.review
        taken = false
        take = recorder.start(to: Tapes.url(c)) ? c : nil
    }

    private func finishTake(_ seconds: Double) {
        guard var c = take, !taken else { return }
        // Trop court pour être une récitation : on recommence simplement.
        guard seconds >= 1 else {
            Tapes.drop(c)
            take = nil
            return
        }
        c.seconds = seconds
        take = c
        taken = true
        Feel.tick()
        Fx.mic.play()
    }

    private func retake() {
        sound.stop()
        if let take { Tapes.drop(take) }
        take = nil
        taken = false
    }

    /// La lanterne que cette séance allume, si elle peut encore s'allumer.
    private var lanternKey: String? {
        guard let day = plan.lantern else { return nil }
        let season = Ramadan.season(store.state.settings, Clock.now)
        return store.state.canLight(day, season, Clock.now) && store.state.lanternOpen(day) ? season.key(day) : nil
    }

    private func confirm(_ c: Clip) {
        sound.stop()
        Feel.success()
        var replaced: [Clip] = []
        let total = surah?.verses.count ?? 0, lantern = lanternKey
        let season = Ramadan.season(store.state.settings, Clock.now)
        let badges = store.state.badges(season, plan.child, Clock.now).count
        store.update { replaced = $0.tape(c, verses: total, lantern: lantern, Clock.now) }
        // Cette lanterne vient-elle de faire gagner un badge (10, 20, tout le mois) ? La fin le fêtera.
        badgeWon = store.state.badges(season, plan.child, Clock.now).count > badges
        for old in replaced { Tapes.drop(old) }
        clip = c
        step = .parent
    }

    /// Réciter à voix haute, sans enregistrement : le parent écoute en direct.
    private func confirmLive() {
        var c = Clip()
        c.id = UUID().uuidString
        c.child = plan.child
        c.surah = plan.portion.surah
        c.from = plan.portion.from
        c.to = plan.portion.to
        c.at = Clock.now
        c.device = store.state.device
        c.review = plan.review
        confirm(c)
    }

    private func give(_ what: Outcome) {
        sound.stop()
        Voice.shared.stop()
        guard let c = clip else { return }
        let now = Clock.now
        switch what {
        case .star:
            store.update { $0.star(c.id, now) }
            // Le dernier enregistrement étoilé de chaque morceau est gardé en souvenir (rapports parent).
            if store.state.has(.reports) { Tapes.keep(c) } else { Tapes.drop(c) }
        case .again:
            store.update { $0.again(c.id, now) }
            Tapes.drop(c)
        case .later:
            break
        }
        outcome = what
        litNow = false
        step = .done
    }

    /// « Réessayer maintenant » : on réécoute le morceau, puis on récite de nouveau.
    private func restart() {
        take = nil
        taken = false
        clip = nil
        outcome = nil
        litNow = false
        index = 0
        run = 0
        spoken.remove(Prompt.record.rawValue)
        step = .recall
    }
}

// MARK: - Les morceaux de l'écran

/// Un mot sur sa tuile : cernée, avec son chant. Celui qui se fait entendre s'allume en or ; ceux qui sont déjà dits
/// s'effacent un peu, sans cesser d'être lisibles.
private struct WordTile: View {
    var text: String
    var size: CGFloat
    var on: Bool
    var said: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Text(text)
            .font(Look.arabic(size))
            .foregroundStyle(said ? Look.ash : Look.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 2)
            .background(shape.fill(on ? Look.goldSoft : (said ? Look.snow : Look.white)))
            .overlay(shape.strokeBorder(on ? Look.gold : Look.line, lineWidth: 2))
            .background(shape.fill(on ? Look.gold : Look.line).offset(y: 3))
            .padding(.bottom, 3)
            .animation(.spring(duration: 0.25), value: on)
    }
}

/// Le numéro d'un verset, dans un petit rond cerné.
private struct VerseNumber: View {
    var number: Int
    var size: CGFloat = 30

    var body: some View {
        Text(String(number))
            .font(Look.caps(size * 0.42))
            .foregroundStyle(Look.ash)
            .frame(width: size, height: size)
            .background(Circle().strokeBorder(Look.line, lineWidth: 2))
    }
}

/// Le haut d'un tableau : le numéro du verset à gauche, le haut-parleur à droite.
private struct BoardTop: View {
    var number: Int
    var playing: Bool

    var body: some View {
        HStack {
            VerseNumber(number: number)
            Spacer()
            Image(systemName: playing ? "speaker.wave.3.fill" : "speaker.wave.2.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(playing ? Look.sky : Look.mute)
                .accessibilityHidden(true)
        }
    }
}

/// Un verset parmi d'autres sur le tableau : son numéro, le texte, et pour le parent la translittération et le sens.
/// Celui qui se fait entendre s'allume en or.
private struct BoardVerse: View {
    var verse: Verse
    var lit: Bool
    /// Le texte seul (pendant l'enregistrement).
    var plain = false

    private var size: CGFloat {
        let n = verse.words.count
        return n > 12 ? 24 : n > 6 ? 28 : 32
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(spacing: 4) {
            HStack(alignment: .top, spacing: 6) {
                VerseNumber(number: verse.n, size: 26)
                ArabicText(text: verse.ar, size: size, color: Look.ink)
                // Un vide de la largeur du numéro : le texte reste au milieu du tableau.
                Color.clear.frame(width: 26, height: 26)
            }
            if !plain {
                Text(verse.tl).font(Look.font(14, .semibold)).foregroundStyle(Look.ash).multilineTextAlignment(.center)
                Text(verse.meaning(Lang.app)).font(Look.font(14, .regular)).foregroundStyle(Look.ink).multilineTextAlignment(.center)
                if let note = verse.note(Lang.app) {
                    Text(note).font(Look.font(12, .regular)).foregroundStyle(Look.ash).multilineTextAlignment(.center)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(shape.fill(lit ? Look.goldSoft : Color.clear))
        .overlay { if lit { shape.strokeBorder(Look.gold, lineWidth: 2) } }
    }
}

/// Le texte arabe, tel quel, de droite à gauche, avec la place qu'il faut pour ses signes.
struct ArabicText: View {
    var text: String
    var size: CGFloat
    var color: Color = Look.ink

    var body: some View {
        Text(text)
            .font(Look.arabic(size))
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .lineSpacing(size * 0.45)
            .minimumScaleFactor(0.6)
            .padding(.vertical, size * 0.18)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .environment(\.layoutDirection, .rightToLeft)
    }
}

/// La basmala, au-dessus du premier verset : on l'entend en appuyant.
struct BasmalaLine: View {
    var text: String
    var color: Color = Look.ash
    var play: () -> Void

    var body: some View {
        Button(action: play) {
            ArabicText(text: text, size: 24, color: color)
        }
        .buttonStyle(Press())
        .accessibilityLabel("Basmala")
    }
}

/// Un bouton qu'il faut tenir : l'étoile ne part pas d'un doigt d'enfant qui effleure l'écran. Il se remplit pendant
/// qu'on le tient.
struct HoldButton: View {
    var title: String
    var icon: String
    var seconds = 1.0
    var action: () -> Void

    @State private var fill = 0.0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 17, weight: .bold))
            Text(title.uppercased()).font(Look.caps(16)).tracking(0.9).lineLimit(1).minimumScaleFactor(0.6)
        }
        .foregroundStyle(Look.ink)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .background(
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Look.gold
                    Look.goldDeep.opacity(0.55).frame(width: geo.size.width * fill)
                }
            }
        )
        .clipShape(shape)
        // Le chant du bouton.
        .background(shape.fill(Look.goldDeep).offset(y: 5))
        .padding(.bottom, 5)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: seconds, maximumDistance: 80) {
            Feel.success()
            fill = 0
            action()
        } onPressingChanged: { down in
            if down { Feel.press(0.4) }
            withAnimation(down ? .linear(duration: seconds) : .easeOut(duration: 0.2)) { fill = down ? 1 : 0 }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }
}
