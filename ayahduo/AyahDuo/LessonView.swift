import SwiftUI

// La séance, en quatre temps : écouter le verset, le répéter mot à mot, s'enregistrer, puis un parent écoute et
// donne l'étoile. Aucune correction automatique : le parent est le juge. « Encore une fois » ne retire rien, le
// morceau revient simplement. Tout se fait sans lire : une voix dit la consigne, les boutons sont des images.
//
// L'enfant apprend sur le champ cobalt : le verset est écrit sur la planche de bois (la louha), la translittération
// et le sens sont dessous, pour le parent. Quand vient le tour du parent, l'écran passe au plâtre clair.

struct LessonView: View {
    enum Outcome: Equatable {
        case star, again, later
    }

    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(Sound.self) private var sound
    @Environment(Recorder.self) private var recorder
    @Environment(Recitations.self) private var recitations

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
    @State private var spoken: Set<String> = []

    private var surah: Surah? { store.surah(plan.portion.surah) }
    private var verses: [Verse] { store.library.verses(plan.portion) }
    private var verse: Verse? { verses.indices.contains(index) ? verses[index] : verses.first }
    private var night: Bool { step == .done && plan.lantern != nil && outcome != .again }
    /// Le tour du parent se passe sur le plâtre clair ; tout le reste, sur le champ de l'enfant.
    private var onPlaster: Bool { step == .parent }

    var body: some View {
        ZStack {
            backdrop
            VStack(spacing: 0) {
                topBar
                if offline { offlineNote }
                content
            }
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
        // L'heure en haut de l'écran : blanche sur le champ et sur la nuit, sombre sur le plâtre du parent.
        .preferredColorScheme(onPlaster ? .light : .dark)
    }

    /// Le fond : le champ cobalt de l'enfant, la nuit quand une lanterne vient de s'allumer, le plâtre du parent.
    @ViewBuilder
    private var backdrop: some View {
        if onPlaster {
            Look.plaster.ignoresSafeArea()
        } else if night {
            NightSky(moon: false)
        } else {
            Zellige(glaze: .field).ignoresSafeArea()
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
        HStack(spacing: 0) {
            IconTile(icon: "xmark", label: tr("Close", "Fermer"), size: 46, glaze: onPlaster ? .white : .ghost) {
                nav.lesson = nil
            }
            StepStars(at: stage.at, count: stage.of, onPlaster: onPlaster)
                .padding(.horizontal, 30)
            // Un vide de la largeur du bouton : les étoiles restent au milieu.
            Color.clear.frame(width: 46, height: 46)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 6)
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
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.brick))
        .padding(.horizontal, 20)
        .padding(.top, 4)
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

    /// Le titre du temps où l'on est, à gauche ; à droite, en petit, le verset où l'on en est.
    private func header(_ text: String, note: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(text)
                .font(Look.display(30))
                .foregroundStyle(onPlaster ? Look.ink : Color.white)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if let note {
                Text(note).font(Look.font(15, .semibold)).foregroundStyle(Color.white.opacity(0.75)).lineLimit(1)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    /// « Verset 1 sur 3 », quand le morceau en compte plusieurs.
    private var verseNote: String? {
        guard verses.count > 1 else { return nil }
        let at = index + 1, of = verses.count
        return tr("Verse \(at) of \(of)", "Verset \(at) sur \(of)")
    }

    /// La taille des lettres sur la planche : un verset long s'écrit plus petit.
    private func boardSize(_ verse: Verse) -> CGFloat {
        let n = verse.words.count
        return n > 14 ? 30 : n > 7 ? 38 : 48
    }

    /// Sous la planche, pour le parent : la translittération, puis le sens.
    private func gloss(_ verse: Verse) -> some View {
        VStack(spacing: 8) {
            Text(verse.tl).font(Look.font(19, .bold)).foregroundStyle(Color.white)
            Text(verse.meaning(Lang.app)).font(Look.font(17, .regular)).foregroundStyle(Color.white.opacity(0.8))
            if let note = verse.note(Lang.app) {
                Text(note).font(Look.font(12, .regular)).foregroundStyle(Color.white.opacity(0.6))
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    /// Le bas de l'écran : un petit carreau pour réécouter, un grand pour avancer.
    private func footer<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 14) { content() }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 14)
    }

    // MARK: Écouter

    private var listenStep: some View {
        VStack(spacing: 0) {
            header(tr("Listen", "Écoute"), note: verseNote)
            ScrollView {
                VStack(spacing: 20) {
                    if let verse {
                        Lawh {
                            VStack(spacing: 6) {
                                BoardTop(number: verse.n, playing: sound.playing == "v\(verse.n)")
                                Spacer(minLength: 0)
                                if index == 0, plan.portion.from == 1, let opening = surah?.basmala {
                                    BasmalaLine(text: opening, color: Look.soot.opacity(0.5)) { Task { await playVerse(1, 1) } }
                                }
                                ArabicText(text: verse.ar, size: boardSize(verse), color: Look.soot)
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: 270)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { run += 1 }
                        gloss(verse)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 18)
            }
            footer {
                IconTile(icon: "speaker.wave.2.fill", label: tr("Listen again", "Réécouter"), size: 66, glaze: .ghost) { run += 1 }
                Button(action: next) {
                    HStack(spacing: 10) {
                        Text(tr("Next", "Suivant"))
                        Image(systemName: "arrow.right").font(.system(size: 18, weight: .heavy))
                    }
                }
                .buttonStyle(Tile(glaze: .saffron))
            }
        }
    }

    // MARK: Mot à mot

    private var wordsStep: some View {
        VStack(spacing: 0) {
            header(tr("Repeat each word", "Répète chaque mot"), note: verseNote)
            ScrollView {
                VStack(spacing: 20) {
                    if let verse {
                        Lawh {
                            VStack(spacing: 6) {
                                BoardTop(number: verse.n, playing: word != nil)
                                Spacer(minLength: 0)
                                Flow(spacing: 4, rightToLeft: true) {
                                    ForEach(Array(verse.words.enumerated()), id: \.offset) { i, text in
                                        Button {
                                            Feel.tick()
                                            Task { await playWord(verse.n, i, alone: true) }
                                        } label: {
                                            // Le mot qui se fait entendre est posé sur un trait de safran.
                                            Text(text)
                                                .font(Look.arabic(verse.words.count > 12 ? 30 : verse.words.count > 6 ? 38 : 46))
                                                .foregroundStyle(Look.soot)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 4)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                        .fill(word == i ? Look.saffron : Color.clear)
                                                        .rotationEffect(.degrees(word == i ? -1.5 : 0))
                                                )
                                                .scaleEffect(word == i ? 1.06 : 1)
                                                .animation(.spring(duration: 0.25), value: word)
                                        }
                                        .buttonStyle(Press())
                                        .accessibilityLabel(tr("Word \(i + 1)", "Mot \(i + 1)"))
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: 270)
                        }
                        VStack(spacing: 8) {
                            Text(verse.tl).font(Look.font(19, .bold)).foregroundStyle(Color.white)
                            Text(tr("Touch a word to hear it again.", "Touche un mot pour le réentendre."))
                                .font(Look.font(16, .regular)).foregroundStyle(Color.white.opacity(0.75))
                        }
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 18)
            }
            footer {
                IconTile(icon: "arrow.counterclockwise", label: tr("Again", "Recommencer"), size: 66, glaze: .ghost) { run += 1 }
                Button(action: next) {
                    HStack(spacing: 10) {
                        Text(tr("Next", "Suivant"))
                        Image(systemName: "arrow.right").font(.system(size: 18, weight: .heavy))
                    }
                }
                .buttonStyle(Tile(glaze: .saffron))
            }
        }
    }

    // MARK: Réviser : la sourate entière

    private var recallStep: some View {
        VStack(spacing: 0) {
            header(surah?.name ?? "")
            ScrollViewReader { proxy in
                ScrollView {
                    Lawh(padding: 10) {
                        VStack(spacing: 2) {
                            if let opening = surah?.basmala {
                                BasmalaLine(text: opening, color: Look.soot.opacity(0.5)) { Task { await playVerse(1, 1) } }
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
                    .padding(.horizontal, 24)
                    .padding(.top, 10)
                    .padding(.bottom, 18)
                }
                .onChange(of: reciting) { _, n in
                    if let n { withAnimation { proxy.scrollTo(n, anchor: .center) } }
                }
            }
            footer {
                IconTile(icon: reciting == nil ? "speaker.wave.2.fill" : "stop.fill", label: tr("Listen to the whole surah", "Écouter toute la sourate"),
                         size: 66, glaze: .ghost) {
                    if reciting == nil { run += 1 } else { sound.stop() }
                }
                Button(action: next) {
                    HStack(spacing: 10) {
                        Image(systemName: "mic.fill").font(.system(size: 18, weight: .bold))
                        Text(tr("I'm ready", "Je suis prêt"))
                    }
                }
                .buttonStyle(Tile(glaze: .saffron))
            }
        }
    }

    // MARK: S'enregistrer

    private var recordStep: some View {
        VStack(spacing: 0) {
            header(tr("Your turn to recite", "À toi de réciter"))
            ScrollView {
                VStack(spacing: 2) {
                    HStack {
                        Spacer()
                        Button {
                            hidden.toggle()
                        } label: {
                            Label(hidden ? tr("Show the text", "Montrer le texte") : tr("By heart", "Par cœur"), systemImage: hidden ? "eye.fill" : "eye.slash.fill")
                        }
                        .buttonStyle(Quiet(color: Color.white))
                    }
                    Lawh(padding: 10) {
                        if hidden {
                            // Par cœur : la planche est lavée, il n'y reste qu'une étoile en creux.
                            Khatam()
                                .stroke(Look.woodDeep.opacity(0.28), lineWidth: 2)
                                .frame(width: 64, height: 64)
                                .frame(maxWidth: .infinity)
                                .frame(height: 190)
                                .accessibilityHidden(true)
                        } else {
                            VStack(spacing: 2) {
                                if plan.portion.from == 1, let opening = surah?.basmala {
                                    ArabicText(text: opening, size: 22, color: Look.soot.opacity(0.5))
                                }
                                ForEach(verses) { verse in
                                    BoardVerse(verse: verse, lit: false, plain: true)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }
            recordControls
                .padding(.horizontal, 24)
                .padding(.bottom, 14)
        }
    }

    @ViewBuilder
    private var recordControls: some View {
        if recorder.access == .denied {
            VStack(spacing: 12) {
                Text(tr("The microphone is off for \(Brand.name). Recite out loud to your parent. (A parent can turn it on in the Settings app.)",
                        "Le micro est coupé pour \(Brand.name). Récite à voix haute devant ton parent. (Un parent peut l'activer dans l'appli Réglages.)"))
                    .font(Look.font(14, .medium)).foregroundStyle(Color.white.opacity(0.8)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Button(tr("I recited", "J'ai récité")) { confirmLive() }.buttonStyle(Tile(glaze: .saffron))
            }
        } else if recorder.recording {
            VStack(spacing: 6) {
                Text(Say.clock(recorder.seconds)).font(Look.font(22, .heavy)).monospacedDigit().foregroundStyle(Color.white)
                Button {
                    finishTake(recorder.stop())
                } label: {
                    ZStack {
                        Circle().fill(Color.white.opacity(0.16)).frame(width: 150, height: 150).scaleEffect(0.75 + 0.25 * recorder.level)
                        Circle().fill(Look.brick).frame(width: 104, height: 104)
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white).frame(width: 34, height: 34)
                    }
                    .frame(height: 150)
                    .animation(.linear(duration: 0.08), value: recorder.level)
                }
                .buttonStyle(Press())
                .accessibilityLabel(tr("Stop", "Arrêter"))
            }
        } else if let take, taken {
            VStack(spacing: 12) {
                HStack(spacing: 14) {
                    IconTile(icon: sound.playing == "take" ? "stop.fill" : "play.fill", label: tr("Listen to yourself", "Te réécouter"), size: 66, glaze: .ghost) {
                        if sound.playing == "take" { sound.stop() } else { Task { await sound.play(Tapes.url(take), tag: "take") } }
                    }
                    IconTile(icon: "arrow.counterclockwise", label: tr("Record again", "Recommencer"), size: 66, glaze: .ghost) { retake() }
                    Text(Say.clock(take.seconds)).font(Look.font(18, .bold)).monospacedDigit().foregroundStyle(Color.white.opacity(0.85))
                    Spacer(minLength: 0)
                }
                Button {
                    confirm(take)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark").font(.system(size: 18, weight: .heavy))
                        Text(tr("That's the one!", "C'est la bonne !"))
                    }
                }
                .buttonStyle(Tile(glaze: .saffron))
            }
        } else {
            VStack(spacing: 6) {
                Button(action: record) {
                    ZStack {
                        Circle().fill(Color.white.opacity(0.14)).frame(width: 132, height: 132)
                        // L'épaisseur du bouton, comme celle d'un carreau.
                        Circle().fill(Color(hex: 0x8F2D1B)).frame(width: 104, height: 104).offset(y: 6)
                        Circle().fill(Look.brick).frame(width: 104, height: 104)
                        Image(systemName: "mic.fill").font(.system(size: 42, weight: .bold)).foregroundStyle(Color.white)
                    }
                }
                .buttonStyle(Press())
                .accessibilityLabel(tr("Record", "Enregistrer"))
                Text(tr("Press, then recite", "Appuie, puis récite")).font(Look.font(17, .bold)).foregroundStyle(Color.white)
                Button(tr("Recite without recording", "Réciter sans s'enregistrer")) { confirmLive() }
                    .buttonStyle(Quiet(color: Color.white.opacity(0.75)))
            }
        }
    }

    // MARK: Le parent

    private var parentStep: some View {
        VStack(spacing: 0) {
            header(tr("Now a grown-up listens", "Au tour du parent d'écouter"))
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 14) {
                                CompanionBadge(size: 52)
                                Text(store.label(plan.portion)).font(Look.font(20, .heavy)).foregroundStyle(Look.ink).lineLimit(2).minimumScaleFactor(0.7)
                            }
                            if let clip, Tapes.has(clip) || Launch.shot != nil {
                                Button {
                                    if sound.playing == "clip" { sound.stop() } else { Task { await sound.play(Tapes.url(clip), tag: "clip") } }
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: sound.playing == "clip" ? "stop.fill" : "play.fill").font(.system(size: 16, weight: .bold))
                                        Text(tr("Listen", "Écouter") + " · " + Say.clock(clip.seconds))
                                    }
                                }
                                .buttonStyle(Tile(glaze: .ink, height: 58))
                            } else {
                                Text(tr("Recited out loud, without a recording.", "Récité à voix haute, sans enregistrement."))
                                    .font(Look.font(15, .medium)).foregroundStyle(Look.ash)
                            }
                        }
                    }
                    Text(tr("You are the judge. A star says “well recited”. “Once more” loses nothing: the verses simply come back.",
                            "Vous êtes le juge. L'étoile dit « bien récité ». « Encore une fois » ne retire rien : les versets reviennent simplement."))
                        .font(Look.font(15, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 18)
            }
            VStack(spacing: 8) {
                if store.state.settings.gateStar {
                    Button {
                        asking = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "star.fill").font(.system(size: 18, weight: .bold))
                            Text(tr("Give the star", "Donner l'étoile"))
                        }
                    }
                    .buttonStyle(Tile(glaze: .saffron))
                } else {
                    HoldButton(title: tr("Hold to give the star", "Maintenir pour donner l'étoile"), icon: "star.fill") { give(.star) }
                }
                HStack(spacing: 10) {
                    Button(tr("Once more", "Encore une fois")) { give(.again) }.buttonStyle(Quiet(color: Look.cobalt))
                    Button(tr("Later", "Plus tard")) { give(.later) }.buttonStyle(Quiet())
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
    }

    // MARK: La fin

    private var doneStep: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    if let day = plan.lantern, outcome != .again {
                        ZStack {
                            StarBurst(running: litNow, color: Look.saffron).frame(width: 260, height: 260)
                            LanternView(lit: litNow, number: day).frame(height: 190)
                        }
                        .padding(.top, 6)
                        Text(tr("Lantern \(day) is lit!", "La lanterne \(day) est allumée !")).font(Look.display(32)).foregroundStyle(Color.white).multilineTextAlignment(.center)
                        if outcome == .star { starLine } else { laterLine }
                        Card {
                            VStack(alignment: .leading, spacing: 8) {
                                Eyebrow(text: tr("Today's good deed", "La bonne action du jour"), color: Look.saffronDeep)
                                Text(Ramadan.deed(day)).font(Look.font(19, .bold)).foregroundStyle(Look.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    } else if outcome == .again {
                        againNote
                    } else {
                        ZStack {
                            StarBurst(running: litNow, color: Look.saffron).frame(width: 260, height: 260)
                            Image(systemName: outcome == .star ? "star.fill" : "checkmark.seal.fill")
                                .font(.system(size: 110, weight: .bold))
                                .foregroundStyle(outcome == .star ? Look.saffron : Color.white)
                                .scaleEffect(litNow ? 1 : 0.4)
                        }
                        .padding(.top, 6)
                        Text(tr("Well done!", "Bravo !")).font(Look.display(40)).foregroundStyle(Color.white)
                        if outcome == .star { starLine } else { laterLine }
                        // La frise de la sourate : un carreau de plus est émaillé pour chaque verset su.
                        if outcome == .star, let total = surah?.verses.count, total > 0 {
                            MosaicStrip(total: total, got: store.state.stars(plan.portion.surah, plan.child), seed: plan.portion.surah,
                                        size: total > 14 ? 10 : 14, onField: true)
                                .padding(.top, 6)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity)
            }
            VStack(spacing: 8) {
                if outcome == .again {
                    Button(tr("Try again now", "Réessayer maintenant")) { restart() }.buttonStyle(Tile(glaze: .saffron))
                    Button(tr("Later", "Plus tard")) { nav.lesson = nil }.buttonStyle(Quiet(color: Color.white.opacity(0.75)))
                } else {
                    Button(tr("Done", "Terminé")) { nav.lesson = nil }.buttonStyle(Tile(glaze: .saffron))
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 14)
        }
    }

    /// « Encore une fois » : rien n'est perdu, on réécoute et on récite de nouveau.
    private var againNote: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 44, weight: .bold))
                .foregroundStyle(Look.ink)
                .frame(width: 120, height: 120)
                .background(Khatam().fill(Look.saffron))
                .padding(.top, 24)
                .accessibilityHidden(true)
            Text(tr("Once more, together", "Encore une fois, ensemble")).font(Look.display(34)).foregroundStyle(Color.white)
            Text(tr("That's how we learn. Listen again, then recite.", "C'est comme ça qu'on apprend. On réécoute, puis on récite."))
                .font(Look.font(18, .medium)).foregroundStyle(Color.white.opacity(0.8))
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var starLine: some View {
        HStack(spacing: 8) {
            Image(systemName: "star.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(Look.saffron)
            Text(count(plan.portion.count, "star", "étoile") + " · " + store.label(plan.portion))
                .font(Look.font(18, .bold))
                .foregroundStyle(Color.white.opacity(0.85))
        }
        .multilineTextAlignment(.center)
    }

    private var laterLine: some View {
        Text(clip == nil || outcome == nil ? tr("See you tomorrow!", "À demain !")
             : tr("It's saved. A parent will listen later and give the star.", "C'est enregistré. Un parent écoutera plus tard et donnera l'étoile."))
            .font(Look.font(17, .semibold))
            .foregroundStyle(Color.white.opacity(0.85))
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
            if outcome == .again {
                await say(.again)
            } else {
                Feel.success()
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
        store.update { replaced = $0.tape(c, verses: total, lantern: lantern, Clock.now) }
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

/// Le numéro d'un verset, dans une étoile au trait.
private struct VerseNumber: View {
    var number: Int
    var color: Color = Look.woodDeep
    var size: CGFloat = 34

    var body: some View {
        Text(String(number))
            .font(Look.display(size * 0.41))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(Khatam().stroke(color, lineWidth: 1.6).padding(1))
    }
}

/// Le haut d'une planche : le numéro du verset à gauche, le haut-parleur à droite.
private struct BoardTop: View {
    var number: Int
    var playing: Bool

    var body: some View {
        HStack {
            VerseNumber(number: number)
            Spacer()
            Image(systemName: playing ? "speaker.wave.3.fill" : "speaker.wave.2.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(playing ? Look.saffronDeep : Look.woodDeep)
                .accessibilityHidden(true)
        }
    }
}

/// Un verset parmi d'autres sur la planche : son numéro, le texte, et pour le parent la translittération et le sens.
/// Celui qui se fait entendre est posé sur du safran.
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
        VStack(spacing: 4) {
            HStack(alignment: .top, spacing: 6) {
                VerseNumber(number: verse.n, size: 28)
                ArabicText(text: verse.ar, size: size, color: Look.soot)
                // Un vide de la largeur du numéro : le texte reste au milieu de la planche.
                Color.clear.frame(width: 28, height: 28)
            }
            if !plain {
                Text(verse.tl).font(Look.font(14, .semibold)).foregroundStyle(Look.woodDeep).multilineTextAlignment(.center)
                Text(verse.meaning(Lang.app)).font(Look.font(14, .regular)).foregroundStyle(Look.soot.opacity(0.7)).multilineTextAlignment(.center)
                if let note = verse.note(Lang.app) {
                    Text(note).font(Look.font(12, .regular)).foregroundStyle(Look.soot.opacity(0.55)).multilineTextAlignment(.center)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(lit ? Look.saffron.opacity(0.45) : Color.clear))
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

/// Un carreau qu'il faut tenir : l'étoile ne part pas d'un doigt d'enfant qui effleure l'écran. Il se remplit pendant
/// qu'on le tient.
struct HoldButton: View {
    var title: String
    var icon: String
    var seconds = 1.0
    var action: () -> Void

    @State private var fill = 0.0

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 18, weight: .bold))
            Text(title).font(Look.font(20, .heavy)).lineLimit(1).minimumScaleFactor(0.6)
        }
        .foregroundStyle(Look.ink)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity)
        .frame(height: 62)
        .background(
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Look.saffron
                    Look.saffronDeep.opacity(0.55).frame(width: geo.size.width * fill)
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        // L'épaisseur du carreau.
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Look.saffronDeep).offset(y: 6))
        .padding(.bottom, 6)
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
