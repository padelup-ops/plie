import SwiftUI

// La séance, en quatre temps : écouter le verset, le répéter mot à mot, s'enregistrer, puis un parent écoute et
// donne l'étoile. Aucune correction automatique : le parent est le juge. « Encore une fois » ne retire rien, le
// morceau revient simplement. Tout se fait sans lire : une voix dit la consigne, les boutons sont des images.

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

    var body: some View {
        ZStack {
            if night { NightSky(moon: true).ignoresSafeArea() } else { Look.paper.ignoresSafeArea() }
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
    }

    // MARK: Le haut de l'écran

    private var progress: Double {
        let n = Double(max(1, verses.count)), total = 2 * n + 2
        switch step {
        case .listen: return Double(index) * 2 / total
        case .words: return (Double(index) * 2 + 1) / total
        case .recall: return 0.12
        case .record: return plan.review ? 0.5 : 2 * n / total
        case .parent: return plan.review ? 0.8 : (2 * n + 1) / total
        case .done: return 1
        }
    }

    private var topBar: some View {
        HStack(spacing: 14) {
            RoundIcon(icon: "xmark", label: tr("Close", "Fermer"), size: 46, color: night ? Color.white.opacity(0.14) : Look.card, ink: night ? .white : Look.grey) {
                nav.lesson = nil
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(night ? Color.white.opacity(0.18) : Look.hair)
                    Capsule().fill(Look.gold).frame(width: max(16, geo.size.width * progress))
                }
            }
            .frame(height: 14)
            .animation(.smooth(duration: 0.4), value: progress)
            .accessibilityHidden(true)
            stepIcon
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var stepIcon: some View {
        let icon: String
        switch step {
        case .listen, .recall: icon = "ear.fill"
        case .words: icon = "text.word.spacing"
        case .record: icon = "mic.fill"
        case .parent: icon = "heart.fill"
        case .done: icon = "star.fill"
        }
        return Image(systemName: icon)
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 46, height: 46)
            .background(Circle().fill(step == .parent ? Look.gold : Look.teal))
            .accessibilityHidden(true)
    }

    private var offlineNote: some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi.slash").font(.system(size: 14, weight: .bold))
            Text(tr("No connection: the recitation can't play. You can still read and recite.", "Pas de connexion : la récitation ne peut pas jouer. On peut quand même lire et réciter."))
                .font(Look.font(13, .semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Look.ink)
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.ember.opacity(0.18)))
        .padding(.horizontal, 18)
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

    // MARK: Écouter

    private func header(_ text: String) -> some View {
        Text(text)
            .font(Look.font(22, .heavy))
            .foregroundStyle(Look.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.top, 6)
    }

    private var listenStep: some View {
        VStack(spacing: 0) {
            header(tr("Listen", "Écoute"))
            ScrollView {
                VStack(spacing: 16) {
                    if index == 0, plan.portion.from == 1, let opening = surah?.basmala {
                        BasmalaLine(text: opening) { Task { await playVerse(1, 1) } }
                    }
                    if let verse {
                        VerseCard(verse: verse, playing: sound.playing == "v\(verse.n)") { run += 1 }
                    }
                }
                .padding(18)
            }
            HStack(spacing: 16) {
                RoundIcon(icon: "speaker.wave.2.fill", label: tr("Listen again", "Réécouter"), size: 68, color: Look.card, ink: Look.tealDeep) { run += 1 }
                Button(action: next) {
                    HStack(spacing: 10) {
                        Text(tr("Next", "Suivant"))
                        Image(systemName: "arrow.right")
                    }
                }
                .buttonStyle(Chunky())
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
        }
    }

    // MARK: Mot à mot

    private var wordsStep: some View {
        VStack(spacing: 0) {
            header(tr("Repeat each word", "Répète chaque mot"))
            ScrollView {
                VStack(spacing: 18) {
                    if let verse {
                        Flow(spacing: 10, rightToLeft: true) {
                            ForEach(Array(verse.words.enumerated()), id: \.offset) { i, text in
                                Button {
                                    Feel.tick()
                                    Task { await playWord(verse.n, i, alone: true) }
                                } label: {
                                    Text(text)
                                        .font(Look.arabic(verse.words.count > 12 ? 28 : 36))
                                        .foregroundStyle(Look.ink)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 12)
                                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(word == i ? Look.gold.opacity(0.45) : Look.card)
                                            .shadow(color: Look.ink.opacity(0.06), radius: 5, y: 2))
                                        .scaleEffect(word == i ? 1.08 : 1)
                                        .animation(.spring(duration: 0.25), value: word)
                                }
                                .buttonStyle(Press())
                                .accessibilityLabel(tr("Word \(i + 1)", "Mot \(i + 1)"))
                            }
                        }
                        Text(verse.tl).font(Look.font(17, .semibold)).foregroundStyle(Look.grey).multilineTextAlignment(.center)
                    }
                }
                .padding(18)
            }
            HStack(spacing: 16) {
                RoundIcon(icon: "arrow.counterclockwise", label: tr("Again", "Recommencer"), size: 68, color: Look.card, ink: Look.tealDeep) { run += 1 }
                Button(action: next) {
                    HStack(spacing: 10) {
                        Text(tr("Next", "Suivant"))
                        Image(systemName: "arrow.right")
                    }
                }
                .buttonStyle(Chunky())
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
        }
    }

    // MARK: Réviser : la sourate entière

    private var recallStep: some View {
        VStack(spacing: 0) {
            header(surah?.name ?? "")
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 12) {
                        if let opening = surah?.basmala {
                            BasmalaLine(text: opening) { Task { await playVerse(1, 1) } }
                        }
                        ForEach(verses) { verse in
                            VerseCard(verse: verse, playing: reciting == verse.n, compact: true) {
                                Task { await playVerse(plan.portion.surah, verse.n) }
                            }
                            .id(verse.n)
                        }
                    }
                    .padding(18)
                }
                .onChange(of: reciting) { _, n in
                    if let n { withAnimation { proxy.scrollTo(n, anchor: .center) } }
                }
            }
            HStack(spacing: 16) {
                RoundIcon(icon: reciting == nil ? "speaker.wave.2.fill" : "stop.fill", label: tr("Listen to the whole surah", "Écouter toute la sourate"),
                          size: 68, color: Look.card, ink: Look.tealDeep) {
                    if reciting == nil { run += 1 } else { sound.stop() }
                }
                Button(action: next) {
                    HStack(spacing: 10) {
                        Image(systemName: "mic.fill")
                        Text(tr("I'm ready", "Je suis prêt"))
                    }
                }
                .buttonStyle(Chunky())
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
        }
    }

    // MARK: S'enregistrer

    private var recordStep: some View {
        VStack(spacing: 0) {
            header(tr("Your turn to recite", "À toi de réciter"))
            ScrollView {
                VStack(spacing: 12) {
                    HStack {
                        Spacer()
                        Button {
                            hidden.toggle()
                        } label: {
                            Label(hidden ? tr("Show the text", "Montrer le texte") : tr("By heart", "Par cœur"), systemImage: hidden ? "eye.fill" : "eye.slash.fill")
                        }
                        .buttonStyle(Quiet(color: Look.tealDeep))
                    }
                    if hidden {
                        Image(systemName: "heart.text.square.fill").font(.system(size: 80)).foregroundStyle(Look.hair).padding(.vertical, 40)
                    } else {
                        if plan.portion.from == 1, let opening = surah?.basmala {
                            Text(opening).font(Look.arabic(24)).foregroundStyle(Look.grey).padding(.vertical, 4)
                        }
                        ForEach(verses) { verse in
                            VerseCard(verse: verse, playing: false, compact: true, plain: true) {}
                        }
                    }
                }
                .padding(18)
            }
            recordControls
                .padding(.horizontal, 18)
                .padding(.bottom, 14)
        }
    }

    @ViewBuilder
    private var recordControls: some View {
        if recorder.access == .denied {
            VStack(spacing: 12) {
                Text(tr("The microphone is off for \(Brand.name). Recite out loud to your parent. (A parent can turn it on in the Settings app.)",
                        "Le micro est coupé pour \(Brand.name). Récite à voix haute devant ton parent. (Un parent peut l'activer dans l'appli Réglages.)"))
                    .font(Look.font(14, .medium)).foregroundStyle(Look.grey).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Button(tr("I recited", "J'ai récité")) { confirmLive() }.buttonStyle(Chunky())
            }
        } else if recorder.recording {
            VStack(spacing: 10) {
                Text(Say.clock(recorder.seconds)).font(Look.font(22, .heavy)).monospacedDigit().foregroundStyle(Look.rose)
                Button {
                    finishTake(recorder.stop())
                } label: {
                    ZStack {
                        Circle().fill(Look.rose.opacity(0.22)).frame(width: 150, height: 150).scaleEffect(0.75 + 0.25 * recorder.level)
                        Circle().fill(Look.rose).frame(width: 104, height: 104)
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white).frame(width: 34, height: 34)
                    }
                    .frame(height: 150)
                    .animation(.linear(duration: 0.08), value: recorder.level)
                }
                .buttonStyle(Press())
                .accessibilityLabel(tr("Stop", "Arrêter"))
            }
        } else if let take, taken {
            VStack(spacing: 12) {
                HStack(spacing: 16) {
                    RoundIcon(icon: sound.playing == "take" ? "stop.fill" : "play.fill", label: tr("Listen to yourself", "Te réécouter"), size: 68, color: Look.card, ink: Look.tealDeep) {
                        if sound.playing == "take" { sound.stop() } else { Task { await sound.play(Tapes.url(take), tag: "take") } }
                    }
                    RoundIcon(icon: "arrow.counterclockwise", label: tr("Record again", "Recommencer"), size: 68, color: Look.card, ink: Look.rose) { retake() }
                    Text(Say.clock(take.seconds)).font(Look.font(18, .bold)).monospacedDigit().foregroundStyle(Look.grey)
                    Spacer(minLength: 0)
                }
                Button {
                    confirm(take)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark")
                        Text(tr("That's the one!", "C'est la bonne !"))
                    }
                }
                .buttonStyle(Chunky())
            }
        } else {
            VStack(spacing: 8) {
                Button(action: record) {
                    ZStack {
                        Circle().fill(Look.rose.opacity(0.18)).frame(width: 136, height: 136)
                        Circle().fill(Look.rose).frame(width: 104, height: 104)
                        Image(systemName: "mic.fill").font(.system(size: 42, weight: .bold)).foregroundStyle(.white)
                    }
                }
                .buttonStyle(Press())
                .accessibilityLabel(tr("Record", "Enregistrer"))
                Text(tr("Press, then recite", "Appuie, puis récite")).font(Look.font(16, .bold)).foregroundStyle(Look.grey)
                Button(tr("Recite without recording", "Réciter sans s'enregistrer")) { confirmLive() }
                    .buttonStyle(Quiet())
            }
        }
    }

    // MARK: Le parent

    private var parentStep: some View {
        VStack(spacing: 0) {
            header(tr("Now a grown-up listens", "Au tour du parent d'écouter"))
            ScrollView {
                VStack(spacing: 16) {
                    CompanionBadge(size: 84)
                    Text(store.label(plan.portion)).font(Look.font(19, .bold)).foregroundStyle(Look.ink)
                    if let clip, Tapes.has(clip) || Launch.shot != nil {
                        Button {
                            if sound.playing == "clip" { sound.stop() } else { Task { await sound.play(Tapes.url(clip), tag: "clip") } }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: sound.playing == "clip" ? "stop.fill" : "play.fill")
                                Text(tr("Listen", "Écouter") + " · " + Say.clock(clip.seconds))
                            }
                        }
                        .buttonStyle(Chunky(color: Look.dusk, deep: Look.night, height: 58))
                    } else {
                        Text(tr("Recited out loud, without a recording.", "Récité à voix haute, sans enregistrement."))
                            .font(Look.font(15, .medium)).foregroundStyle(Look.grey)
                    }
                    Text(tr("You are the judge. A star says “well recited”. “Once more” loses nothing: the verses simply come back.",
                            "Vous êtes le juge. L'étoile dit « bien récité ». « Encore une fois » ne retire rien : les versets reviennent simplement."))
                        .font(Look.font(14, .medium)).foregroundStyle(Look.grey).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                .padding(18)
            }
            VStack(spacing: 10) {
                if store.state.settings.gateStar {
                    Button {
                        asking = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "star.fill")
                            Text(tr("Give the star", "Donner l'étoile"))
                        }
                        .foregroundStyle(Look.nightDeep)
                    }
                    .buttonStyle(Chunky(color: Look.gold, deep: Look.goldDeep))
                } else {
                    HoldButton(title: tr("Hold to give the star", "Maintenir pour donner l'étoile"), icon: "star.fill") { give(.star) }
                }
                HStack(spacing: 10) {
                    Button(tr("Once more", "Encore une fois")) { give(.again) }.buttonStyle(Quiet(color: Look.tealDeep))
                    Button(tr("Later", "Plus tard")) { give(.later) }.buttonStyle(Quiet())
                }
            }
            .padding(.horizontal, 18)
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
                            StarBurst(running: litNow, color: Look.gold).frame(width: 260, height: 260)
                            LanternView(lit: litNow, number: day).frame(height: 190)
                        }
                        .padding(.top, 10)
                        Text(tr("Lantern \(day) is lit!", "La lanterne \(day) est allumée !")).font(Look.font(28, .heavy)).foregroundStyle(.white).multilineTextAlignment(.center)
                        if outcome == .star { starLine(onNight: true) } else { laterLine(onNight: true) }
                        VStack(spacing: 8) {
                            Label(tr("Today's good deed", "La bonne action du jour"), systemImage: "hands.sparkles.fill")
                                .font(Look.font(14, .heavy)).foregroundStyle(Look.goldDeep)
                            Text(Ramadan.deed(day)).font(Look.font(19, .bold)).foregroundStyle(Look.ink).multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Look.paper))
                    } else if outcome == .again {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 46, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 110, height: 110).background(Circle().fill(Look.teal)).padding(.top, 30)
                        Text(tr("Once more, together", "Encore une fois, ensemble")).font(Look.font(28, .heavy)).foregroundStyle(Look.ink).multilineTextAlignment(.center)
                        Text(tr("That's how we learn. Listen again, then recite.", "C'est comme ça qu'on apprend. On réécoute, puis on récite."))
                            .font(Look.font(17, .medium)).foregroundStyle(Look.grey).multilineTextAlignment(.center)
                    } else {
                        ZStack {
                            StarBurst(running: litNow, color: Look.gold).frame(width: 260, height: 260)
                            Image(systemName: outcome == .star ? "star.fill" : "checkmark.seal.fill")
                                .font(.system(size: 110, weight: .bold))
                                .foregroundStyle(outcome == .star ? Look.gold : Look.teal)
                                .scaleEffect(litNow ? 1 : 0.4)
                        }
                        .padding(.top, 10)
                        Text(tr("Well done!", "Bravo !")).font(Look.font(34, .heavy)).foregroundStyle(Look.ink)
                        if outcome == .star { starLine(onNight: false) } else { laterLine(onNight: false) }
                    }
                }
                .padding(22)
                .frame(maxWidth: .infinity)
            }
            VStack(spacing: 10) {
                if outcome == .again {
                    Button(tr("Try again now", "Réessayer maintenant")) { restart() }.buttonStyle(Chunky())
                    Button(tr("Later", "Plus tard")) { nav.lesson = nil }.buttonStyle(Quiet())
                } else {
                    Button(tr("Done", "Terminé")) { nav.lesson = nil }
                        .buttonStyle(Chunky(color: night ? Look.gold : Look.teal, deep: night ? Look.goldDeep : Look.tealDeep))
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
        }
    }

    private func starLine(onNight: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "star.fill").foregroundStyle(Look.gold)
            Text(count(plan.portion.count, "star", "étoile") + " · " + store.label(plan.portion))
        }
        .font(Look.font(18, .bold))
        .foregroundStyle(onNight ? Color.white.opacity(0.85) : Look.grey)
        .multilineTextAlignment(.center)
    }

    private func laterLine(onNight: Bool) -> some View {
        Text(clip == nil || outcome == nil ? tr("See you tomorrow!", "À demain !")
             : tr("It's saved. A parent will listen later and give the star.", "C'est enregistré. Un parent écoutera plus tard et donnera l'étoile."))
            .font(Look.font(17, .semibold))
            .foregroundStyle(onNight ? Color.white.opacity(0.85) : Look.grey)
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

/// Un verset : son numéro, le texte arabe, la translittération pour le parent, le sens.
struct VerseCard: View {
    var verse: Verse
    var playing: Bool
    var compact = false
    /// Sans bouton d'écoute (pendant l'enregistrement).
    var plain = false
    var play: () -> Void

    private var size: CGFloat {
        let n = verse.words.count
        if compact { return n > 12 ? 24 : 28 }
        return n > 14 ? 28 : n > 7 ? 34 : 42
    }

    var body: some View {
        VStack(spacing: compact ? 8 : 14) {
            HStack {
                Text("\(verse.n)")
                    .font(Look.font(14, .heavy))
                    .foregroundStyle(Look.tealDeep)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Look.teal.opacity(0.16)))
                Spacer()
                if !plain {
                    Image(systemName: playing ? "speaker.wave.3.fill" : "speaker.wave.2")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(playing ? Look.goldDeep : Look.faint)
                }
            }
            ArabicText(text: verse.ar, size: size)
            if !plain {
                Text(verse.tl).font(Look.font(compact ? 14 : 16, .semibold)).foregroundStyle(Look.grey).multilineTextAlignment(.center)
                Text(verse.meaning(Lang.app)).font(Look.font(compact ? 14 : 16, .medium)).foregroundStyle(Look.ink.opacity(0.8)).multilineTextAlignment(.center)
                if let note = verse.note(Lang.app) {
                    Text(note).font(Look.font(12, .regular)).foregroundStyle(Look.grey).multilineTextAlignment(.center)
                }
            }
        }
        .padding(compact ? 14 : 20)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(playing ? Look.gold.opacity(0.16) : Look.card)
            .shadow(color: Look.ink.opacity(0.06), radius: 10, y: 4))
        .contentShape(Rectangle())
        .onTapGesture { if !plain { play() } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(plain ? [] : .isButton)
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
            .padding(.vertical, size * 0.18)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .environment(\.layoutDirection, .rightToLeft)
    }
}

/// La basmala, au-dessus du premier verset : on l'entend en appuyant.
struct BasmalaLine: View {
    var text: String
    var play: () -> Void

    var body: some View {
        Button(action: play) {
            ArabicText(text: text, size: 26, color: Look.grey)
        }
        .buttonStyle(Press())
        .accessibilityLabel("Basmala")
    }
}

/// Un bouton qu'il faut tenir : l'étoile ne part pas d'un doigt d'enfant qui effleure l'écran.
struct HoldButton: View {
    var title: String
    var icon: String
    var seconds = 1.0
    var action: () -> Void

    @State private var fill = 0.0

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
            Text(title).lineLimit(1).minimumScaleFactor(0.6)
        }
        .font(Look.font(20, .bold))
        .foregroundStyle(Look.nightDeep)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity)
        .frame(height: 64)
        .background(
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Look.gold
                    Look.goldDeep.opacity(0.55).frame(width: geo.size.width * fill)
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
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
