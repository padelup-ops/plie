import SwiftUI

// L'installation, faite par le parent en moins d'une minute : qui accompagne, le prénom et l'âge de l'enfant, puis
// comment se passe une séance. Aucun compte, aucune adresse : un prénom suffit, et il ne quitte pas l'appareil.
// Un deuxième appareil de la famille peut aussi entrer ici avec le lien reçu du premier.

struct OnboardingView: View {
    @Environment(FamilyStore.self) private var store
    @Environment(FamilyEngine.self) private var duo
    @Environment(Nav.self) private var nav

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
            if step == 0 { NightSky(moon: true).ignoresSafeArea() } else { Look.paper.ignoresSafeArea() }
            switch step {
            case 0: welcome
            case 1: who
            case 2: child
            case 9: join
            default: how
            }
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

    private var welcome: some View {
        VStack(spacing: 16) {
            HStack {
                Spacer()
                Button {
                    store.update { $0.lang = Lang.app == .fr ? .en : .fr }
                } label: {
                    Label(Lang.app == .fr ? "English" : "Français", systemImage: "globe")
                        .font(Look.font(14, .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 14).frame(height: 40)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                }
                .buttonStyle(Press())
            }
            Spacer(minLength: 0)
            LanternView(lit: true, today: true).frame(height: 210)
            Text(Brand.name).font(Look.font(44, .heavy)).foregroundStyle(.white)
            Text(tr("A parent and a child memorize the short surahs together, five minutes a day.",
                    "Un parent et son enfant mémorisent ensemble les sourates courtes, cinq minutes par jour."))
                .font(Look.font(19, .semibold)).foregroundStyle(Color.white.opacity(0.85)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text(tr("This part is for the parent.", "Cette partie est pour le parent.")).font(Look.font(14, .bold)).foregroundStyle(Look.gold)
            Button {
                joining = false
                go(1)
            } label: {
                Text(tr("Get started", "Commencer")).foregroundStyle(Look.nightDeep)
            }
            .buttonStyle(Chunky(color: Look.gold, deep: Look.goldDeep))
            Button(tr("I have a family link", "J'ai un lien de famille")) {
                joining = true
                go(1)
            }
            .buttonStyle(Quiet(color: Color.white.opacity(0.8)))
        }
        .padding(22)
    }

    // MARK: Les étapes du parent

    private func page<Content: View>(_ title: String, _ text: String, back: Int, next: String, ready: Bool, action: @escaping () -> Void,
                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            HStack {
                RoundIcon(icon: "chevron.left", label: tr("Back", "Retour"), size: 46, color: Look.card, ink: Look.ink) { go(back) }
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(title).font(Look.font(30, .heavy)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                    Text(text).font(Look.font(16, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
                    content()
                }
                .padding(22)
            }
            .scrollDismissesKeyboard(.interactively)
            Button(next, action: action)
                .buttonStyle(Chunky())
                .disabled(!ready)
                .padding(.horizontal, 18)
                .padding(.bottom, 14)
        }
    }

    private var who: some View {
        let choices = Lang.app == .fr ? ["Maman", "Papa", "Mamie", "Papi"] : ["Mom", "Dad", "Grandma", "Grandpa"]
        return page(tr("Who is learning with the child?", "Qui accompagne l'enfant ?"),
                    tr("This name signs the stars and the encouragements.", "Ce nom signe les étoiles et les encouragements."),
                    back: 0, next: tr("Next", "Suivant"), ready: !FamilyState.clean(companion).isEmpty) {
            store.update { $0.companion = FamilyState.clean(companion) }
            go(joining ? 9 : 2)
        } content: {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(choices, id: \.self) { choice in
                    Button {
                        Feel.tick()
                        companion = choice
                    } label: {
                        Text(choice)
                            .font(Look.font(19, .bold))
                            .foregroundStyle(companion == choice ? .white : Look.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 60)
                            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(companion == choice ? Look.teal : Look.card))
                    }
                    .buttonStyle(Press())
                }
            }
            Field(title: tr("Or another name", "Ou un autre nom"), text: $companion)
        }
    }

    private var child: some View {
        page(tr("Your child", "Votre enfant"),
             tr("A first name and an age are enough. They stay on this device.", "Un prénom et un âge suffisent. Ils restent sur cet appareil."),
             back: 1, next: tr("Next", "Suivant"), ready: !FamilyState.clean(name).isEmpty) {
            go(3)
        } content: {
            ChildForm(name: $name, age: $age, emblem: $emblem, tint: $tint)
        }
    }

    private var how: some View {
        let steps: [(String, String, String)] = [
            ("ear.fill", tr("Listen", "Écouter"), tr("The verse is recited, slowly.", "Le verset est récité, lentement.")),
            ("text.word.spacing", tr("Repeat", "Répéter"), tr("Word by word, each word on its own.", "Mot à mot, chaque mot à part.")),
            ("mic.fill", tr("Recite", "Réciter"), tr("Your child records their recitation.", "Votre enfant enregistre sa récitation.")),
            ("star.fill", tr("The star", "L'étoile"), tr("You listen and you give the star. You are the judge.", "Vous écoutez et vous donnez l'étoile. Vous êtes le juge.")),
        ]
        let typed = FamilyState.clean(name)
        let who = typed.isEmpty ? tr("your child", "votre enfant") : typed
        return page(tr("Five minutes, together", "Cinq minutes, ensemble"),
                    tr("Sit next to \(who). Each session has four steps.", "Installez-vous à côté de \(who). Chaque séance a quatre temps."),
                    back: 2, next: tr("Let's go", "C'est parti"), ready: true) {
            finish()
        } content: {
            VStack(spacing: 12) {
                ForEach(steps, id: \.0) { item in
                    HStack(spacing: 14) {
                        Image(systemName: item.0)
                            .font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 50, height: 50).background(Circle().fill(item.0 == "star.fill" ? Look.gold : Look.teal))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.1).font(Look.font(18, .bold)).foregroundStyle(Look.ink)
                            Text(item.2).font(Look.font(15, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            Card(color: Look.teal.opacity(0.10)) {
                VStack(alignment: .leading, spacing: 8) {
                    Label(Brand.privacy, systemImage: "lock.shield.fill").font(Look.font(15, .bold)).foregroundStyle(Look.tealDeep)
                    Text(Brand.storage).font(Look.font(14, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
                    Text(tr("The recitations play from the internet (Quran Foundation): a connection is needed to listen. The microphone is only used when your child records.",
                            "Les récitations s'écoutent par internet (Quran Foundation) : il faut une connexion pour écouter. Le micro ne sert que lorsque votre enfant s'enregistre."))
                        .font(Look.font(14, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
                }
            }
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
             back: 1, next: duo.busy ? tr("Joining…", "Connexion…") : tr("Join", "Rejoindre"), ready: !link.isEmpty && !duo.busy && duo.mode != .off) {
            duo.join(link)
        } content: {
            Field(title: tr("The family link", "Le lien de famille"), text: $link)
            if duo.mode == .off {
                Text(tr("iCloud isn't available on this device, so it can't join a family.", "iCloud n'est pas disponible sur cet appareil : il ne peut pas rejoindre une famille."))
                    .font(Look.font(14, .semibold)).foregroundStyle(Look.rose).fixedSize(horizontal: false, vertical: true)
            }
            if let fault = duo.fault {
                Text(fault.message).font(Look.font(14, .semibold)).foregroundStyle(Look.rose).fixedSize(horizontal: false, vertical: true)
                if let detail = fault.detail { Text(detail).font(Look.font(12, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true) }
            }
            Text(tr("Only join a link that you sent yourself from your other device.", "Ne rejoignez qu'un lien que vous avez envoyé vous-même depuis votre autre appareil."))
                .font(Look.font(14, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Un champ de texte simple, avec son titre.
struct Field: View {
    var title: String
    @Binding var text: String

    var body: some View {
        TextField(title, text: $text)
            .font(Look.font(19, .semibold))
            .foregroundStyle(Look.ink)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .padding(.horizontal, 16)
            .frame(height: 58)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.card))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Look.hair, lineWidth: 1))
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
                EmblemView(emblem: emblem, tint: tint, size: 64)
                Field(title: tr("First name", "Prénom"), text: $name)
            }
            HStack {
                Text(tr("Age", "Âge")).font(Look.font(18, .bold)).foregroundStyle(Look.ink)
                Spacer()
                RoundIcon(icon: "minus", label: tr("Younger", "Plus jeune"), size: 46, color: Look.card, ink: Look.ink) {
                    if age > Child.ages.lowerBound { age -= 1 }
                }
                Text("\(age)").font(Look.font(26, .heavy)).foregroundStyle(Look.ink).monospacedDigit().frame(width: 50)
                RoundIcon(icon: "plus", label: tr("Older", "Plus âgé"), size: 46, color: Look.card, ink: Look.ink) {
                    if age < Child.ages.upperBound { age += 1 }
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                ForEach(Look.emblems.indices, id: \.self) { i in
                    Button {
                        Feel.tick()
                        emblem = i
                    } label: {
                        Image(systemName: Look.emblems[i])
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(emblem == i ? .white : Look.grey)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(emblem == i ? Look.tint(tint) : Look.card))
                    }
                    .buttonStyle(Press())
                    .accessibilityLabel(tr("Picture \(i + 1)", "Image \(i + 1)"))
                }
            }
            HStack(spacing: 12) {
                ForEach(Look.tints.indices, id: \.self) { i in
                    Button {
                        Feel.tick()
                        tint = i
                    } label: {
                        Circle().fill(Look.tints[i]).frame(width: 40, height: 40)
                            .overlay(Circle().strokeBorder(Look.ink.opacity(tint == i ? 0.8 : 0), lineWidth: 3).padding(-5))
                    }
                    .buttonStyle(Press())
                    .accessibilityLabel(tr("Colour \(i + 1)", "Couleur \(i + 1)"))
                }
            }
            .padding(.leading, 5)
        }
    }
}
