import SwiftUI

// L'installation, faite par le parent en moins d'une minute : qui accompagne, le prénom et l'âge de l'enfant, puis
// comment se passe une séance. Aucun compte, aucune adresse : un prénom suffit, et il ne quitte pas l'appareil.
// Un deuxième appareil de la famille peut aussi entrer ici avec le lien reçu du premier.
//
// Tout se passe sur le blanc du monde : les deux lanternes accueillent, puis la grande pose les questions dans sa bulle.

struct OnboardingView: View {
    @Environment(FamilyStore.self) private var store
    @Environment(FamilyEngine.self) private var duo
    @Environment(Nav.self) private var nav

    @Environment(\.screen) private var screen
    @State private var companion = ""
    @State private var name = ""
    @State private var age = 7
    @State private var emblem = 0
    @State private var tint = 0
    @State private var joining = false
    @State private var link = ""

    /// 0 : bienvenue ; 1 : qui accompagne ; 2 : l'enfant ; 3 : comment ça marche ; 9 : rejoindre la famille par un lien.
    private var step: Int { nav.onboarding }

    private func go(_ n: Int) {
        Feel.press(0.5)
        withAnimation(.smooth(duration: 0.3)) { nav.onboarding = n }
    }

    var body: some View {
        ZStack {
            Look.white.ignoresSafeArea()
            Group {
                switch step {
                case 0: welcome
                case 1: who
                case 2: child
                case 9: join
                default: how
                }
            }
            // Sur un iPad, les étapes sont agrandies d'un bloc.
            .zoomed()
        }
        .onChange(of: duo.arrivals, initial: true) { _, _ in
            // Un lien de famille ouvert depuis Messages : le parent dit qui il est, puis choisit de rejoindre.
            guard let url = duo.offered else { return }
            link = url.absoluteString
            joining = true
            if step == 0 || step == 2 || step == 3 { nav.onboarding = 1 }
        }
        .onAppear {
            // Pour les captures d'écran : des champs déjà remplis.
            if Launch.shot != nil, step > 0 {
                companion = tr("Mom", "Maman")
                name = "Yanis"
            }
        }
    }

    // MARK: Bienvenue

    /// Le bouton de langue : petit, blanc, cerné.
    private var language: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button {
            store.update { $0.lang = Lang.app == .fr ? .en : .fr }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "globe").font(.system(size: 13, weight: .heavy))
                Text(Lang.app == .fr ? "English" : "Français").font(Look.caps(12)).textCase(.uppercase).tracking(0.8)
            }
            .foregroundStyle(Look.ash)
            .padding(.horizontal, 11)
            .frame(height: 36)
            .background(shape.fill(Look.white))
            .overlay(shape.strokeBorder(Look.line, lineWidth: 2))
            .background(shape.fill(Look.line).offset(y: 3))
            .padding(.bottom, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
    }

    /// Le nom de l'appli et sa promesse.
    private var welcomeWords: some View {
        VStack(spacing: 0) {
            Text(Brand.name)
                .font(Look.display(44))
                .foregroundStyle(Look.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(tr("A parent and a child memorize the short surahs together, five minutes a day.",
                    "Un parent et son enfant mémorisent ensemble les sourates courtes, cinq minutes par jour."))
                .font(Look.font(18, .bold))
                .foregroundStyle(Look.ash)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
                .padding(.horizontal, 16)
        }
    }

    /// Pour qui est cette partie, et les deux façons de commencer.
    private var welcomeButtons: some View {
        VStack(spacing: 0) {
            Text(tr("This part is for the parent.", "Cette partie est pour le parent."))
                .font(Look.caps(12))
                .textCase(.uppercase)
                .tracking(0.9)
                .foregroundStyle(Look.goldDeep)
                .padding(.bottom, 12)
            Button(tr("Get started", "Commencer")) {
                joining = false
                go(1)
            }
            .buttonStyle(Tile(glaze: .gold))
            Button(tr("I have a family link", "J'ai un lien de famille")) {
                joining = true
                go(1)
            }
            .buttonStyle(Quiet())
            .frame(maxWidth: .infinity)
        }
    }

    private var welcome: some View {
        GeometryReader { geo in
            if screen.book {
                // Livre ouvert : les deux lanternes sur la page de gauche, les mots et les boutons sur celle de droite.
                HStack(spacing: 0) {
                    Duo(pose: .wave, glow: true, size: min(250, geo.size.height * 0.4))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: 0) {
                        Spacer(minLength: 10)
                        welcomeWords
                        Spacer(minLength: 12)
                        welcomeButtons
                        Spacer(minLength: 10)
                    }
                    .padding(.horizontal, 28)
                    .frame(maxWidth: 480)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .overlay(alignment: .topTrailing) {
                    language
                        .padding(.top, 8)
                        .padding(.trailing, 20)
                }
            } else {
                // Sur un petit écran, les lanternes rapetissent pour laisser la place aux mots.
                let size = min(170, max(104, geo.size.height * 0.26))
                VStack(spacing: 0) {
                    HStack {
                        Spacer()
                        language
                    }
                    .besideCamera()
                    .padding(.top, 8)
                    Spacer(minLength: 10)
                    Duo(pose: .wave, glow: true, size: size)
                    welcomeWords
                        .padding(.top, 22)
                    Spacer(minLength: 12)
                    welcomeButtons
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 6)
                .frame(maxWidth: 560)
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }

    // MARK: Les étapes du parent

    /// Une étape : le retour et la barre d'avancée, la grande lanterne qui pose la question dans sa bulle, puis de
    /// quoi répondre, et le bouton pour continuer.
    private func page<Content: View>(_ title: String, _ text: String, back: Int, at: Double, pose: Mascot.Pose = .idle, next: String, ready: Bool,
                                     action: @escaping () -> Void, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                IconTile(icon: "chevron.left", label: tr("Back", "Retour"), size: 40, glaze: .ghost) { go(back) }
                ProgressTrack(value: at)
            }
            .besideCamera(20)
            .padding(.leading, 10)
            .padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .bottom, spacing: 8) {
                            Mascot(hue: .sky, pose: pose).frame(width: 74)
                            Speech {
                                Text(title)
                                    .font(Look.font(18, .heavy))
                                    .foregroundStyle(Look.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            .padding(.bottom, 18)
                        }
                        Text(text).font(Look.font(15, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
                    }
                    content()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 22)
            }
            .scrollDismissesKeyboard(.interactively)
            Button(next, action: action)
                .buttonStyle(Tile(glaze: .gold))
                .disabled(!ready)
                .padding(.horizontal, 20)
                .padding(.bottom, 14)
        }
        .column()
        // iPhone Duo ouvert : les deux lanternes restent sur la page de gauche, comme à l'accueil ; l'étape est à droite.
        .rightPage { Duo(pose: .wave, glow: true, size: min(250, screen.size.height * 0.4)) }
    }

    private var who: some View {
        let choices = Lang.app == .fr ? ["Maman", "Papa", "Mamie", "Papi"] : ["Mom", "Dad", "Grandma", "Grandpa"]
        return page(tr("Who is learning with the child?", "Qui accompagne l'enfant ?"),
                    tr("This name signs the stars and the encouragements.", "Ce nom signe les étoiles et les encouragements."),
                    back: 0, at: 0.25, pose: .wave, next: tr("Next", "Suivant"), ready: !FamilyState.clean(companion).isEmpty) {
            store.update { $0.companion = FamilyState.clean(companion) }
            go(joining ? 9 : 2)
        } content: {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(choices, id: \.self) { choice in
                    let on = companion == choice
                    Button {
                        Feel.tick()
                        companion = choice
                    } label: {
                        // Une carte cernée sur son chant ; la choisie passe au bleu ciel.
                        Text(choice)
                            .font(Look.font(17, .bold))
                            .foregroundStyle(on ? Look.skyDeep : Look.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? Look.skySoft : Look.white))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Look.sky : Look.line, lineWidth: 2))
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? Look.sky : Look.line).offset(y: 3))
                            .padding(.bottom, 3)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(Press())
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Field(title: tr("Or another name", "Ou un autre nom"), text: $companion)
        }
    }

    private var child: some View {
        page(tr("Your child", "Votre enfant"),
             tr("A first name and an age are enough. They stay on this device.", "Un prénom et un âge suffisent. Ils restent sur cet appareil."),
             back: 1, at: 0.55, next: tr("Next", "Suivant"), ready: !FamilyState.clean(name).isEmpty) {
            go(3)
        } content: {
            ChildForm(name: $name, age: $age, emblem: $emblem, tint: $tint)
        }
    }

    private var how: some View {
        // Écouter en bleu ciel, répéter en menthe, réciter en corail comme le bouton du micro, et l'étoile en or.
        let steps: [(String, String, String, Hue)] = [
            ("ear.fill", tr("Listen", "Écouter"), tr("The verse is recited, slowly.", "Le verset est récité, lentement."), .sky),
            ("text.word.spacing", tr("Repeat", "Répéter"), tr("Word by word, each word on its own.", "Mot à mot, chaque mot à part."), .mint),
            ("mic.fill", tr("Recite", "Réciter"), tr("Your child records their recitation.", "Votre enfant enregistre sa récitation."), .coral),
            ("star.fill", tr("The star", "L'étoile"), tr("You listen and you give the star. You are the judge.", "Vous écoutez et vous donnez l'étoile. Vous êtes le juge."), .gold),
        ]
        let typed = FamilyState.clean(name)
        let who = typed.isEmpty ? tr("your child", "votre enfant") : typed
        return page(tr("Five minutes, together", "Cinq minutes, ensemble"),
                    tr("Sit next to \(who). Each session has four steps.", "Installez-vous à côté de \(who). Chaque séance a quatre temps."),
                    back: 2, at: 0.85, next: tr("Let's go", "C'est parti"), ready: true) {
            finish()
        } content: {
            VStack(spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, item in
                    HStack(spacing: 14) {
                        Image(systemName: item.0)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(item.3.ink)
                            .frame(width: 46, height: 46)
                            .background(Circle().fill(item.3.face))
                            .background(Circle().fill(item.3.edge).offset(y: 3))
                            .padding(.bottom, 3)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.1).font(Look.font(18, .bold)).foregroundStyle(Look.ink)
                            Text(item.2).font(Look.font(15, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 11)
                    if i < steps.count - 1 { Hairline() }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lock.shield.fill").font(.system(size: 15, weight: .bold))
                    Text(Brand.privacy).font(Look.font(15, .bold)).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Look.greenDeep)
                Text(Brand.storage).font(Look.font(14, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
                Text(tr("The recitations play from the internet (Quran Foundation): a connection is needed to listen. The microphone is only used when your child records.",
                        "Les récitations s'écoutent par internet (Quran Foundation) : il faut une connexion pour écouter. Le micro ne sert que lorsque votre enfant s'enregistre."))
                    .font(Look.font(14, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Look.greenSoft))
            // Les deux lanternes, prêtes à partir.
            Duo(pose: .cheer, eyes: .happy, size: 84)
                .frame(maxWidth: .infinity)
                .padding(.top, 2)
        }
    }

    private func finish() {
        Feel.success()
        let now = Clock.now
        store.update {
            $0.companion = FamilyState.clean(companion)
            $0.addChild(name: name, age: age, emblem: emblem, tint: tint, now)
            $0.onboarded = true
        }
    }

    // MARK: Rejoindre la famille depuis un deuxième appareil

    private var join: some View {
        page(tr("Join your family", "Rejoindre votre famille"),
             tr("On the first device, open Parents, then Family link, and send yourself the link. Paste it here.",
                "Sur le premier appareil, ouvrez Parents, puis Lien familial, et envoyez-vous le lien. Collez-le ici."),
             back: 1, at: 0.6, next: duo.busy ? tr("Joining…", "Connexion…") : tr("Join", "Rejoindre"), ready: !link.isEmpty && !duo.busy && duo.mode != .off) {
            duo.join(link)
        } content: {
            Field(title: tr("The family link", "Le lien de famille"), text: $link)
            if duo.mode == .off {
                Text(tr("iCloud isn't available on this device, so it can't join a family.", "iCloud n'est pas disponible sur cet appareil : il ne peut pas rejoindre une famille."))
                    .font(Look.font(14, .semibold)).foregroundStyle(Look.coral).fixedSize(horizontal: false, vertical: true)
            }
            if let fault = duo.fault {
                Text(fault.message).font(Look.font(14, .semibold)).foregroundStyle(Look.coral).fixedSize(horizontal: false, vertical: true)
                if let detail = fault.detail { Text(detail).font(Look.font(12, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true) }
            }
            Text(tr("Only join a link that you sent yourself from your other device.", "Ne rejoignez qu'un lien que vous avez envoyé vous-même depuis votre autre appareil."))
                .font(Look.font(14, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Un champ de texte simple, avec son titre.
struct Field: View {
    var title: String
    @Binding var text: String

    var body: some View {
        TextField(title, text: $text)
            .font(Look.font(18, .semibold))
            .foregroundStyle(Look.ink)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .padding(.horizontal, 16)
            .frame(height: 56)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.white))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Look.line, lineWidth: 2))
    }
}

/// Le prénom, l'âge, l'emblème et la couleur d'un enfant. Aucune photo, aucun visage.
struct ChildForm: View {
    @Binding var name: String
    @Binding var age: Int
    @Binding var emblem: Int
    @Binding var tint: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                // L'emblème choisi, sur le rond de sa couleur.
                EmblemView(emblem: emblem, tint: tint, size: 60)
                Field(title: tr("First name", "Prénom"), text: $name)
            }
            HStack(spacing: 8) {
                Text(tr("Age", "Âge")).font(Look.font(18, .bold)).foregroundStyle(Look.ink)
                Spacer()
                IconTile(icon: "minus", label: tr("Younger", "Plus jeune"), size: 46) {
                    if age > Child.ages.lowerBound { age -= 1 }
                }
                Text(String(age)).font(Look.display(26)).foregroundStyle(Look.ink).monospacedDigit().frame(width: 50)
                IconTile(icon: "plus", label: tr("Older", "Plus âgé"), size: 46) {
                    if age < Child.ages.upperBound { age += 1 }
                }
            }
            // Les emblèmes : des ronds ; celui qu'on choisit prend la couleur de l'enfant et se cercle de bleu ciel.
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 8) {
                ForEach(Look.emblems.indices, id: \.self) { i in
                    let on = emblem == i
                    Button {
                        Feel.tick()
                        emblem = i
                    } label: {
                        ZStack {
                            if on {
                                EmblemView(emblem: i, tint: tint, size: 40)
                            } else {
                                Image(systemName: Look.emblems[i])
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(Look.ash)
                                    .frame(width: 40, height: 40)
                                    .background(Circle().fill(Look.snow))
                                    .overlay(Circle().strokeBorder(Look.line, lineWidth: 2))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .overlay { if on { Circle().stroke(Look.sky, lineWidth: 3).frame(width: 50, height: 50) } }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(Press())
                    .accessibilityLabel(tr("Picture \(i + 1)", "Image \(i + 1)"))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            // Les couleurs : des ronds pleins sur leur chant, le choisi cerclé de bleu ciel.
            HStack(spacing: 0) {
                ForEach(Look.tints.indices, id: \.self) { i in
                    let on = tint == i
                    Button {
                        Feel.tick()
                        tint = i
                    } label: {
                        Circle()
                            .fill(Look.tints[i].face)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Look.tints[i].edge).offset(y: 3))
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .overlay { if on { Circle().stroke(Look.sky, lineWidth: 3).frame(width: 46, height: 46).offset(y: 1.5) } }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(Press())
                    .accessibilityLabel(tr("Colour \(i + 1)", "Couleur \(i + 1)"))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }
}
