import SwiftUI

// L'installation, faite par le parent en moins d'une minute : qui accompagne, le prénom et l'âge de l'enfant, puis
// comment se passe une séance. Aucun compte, aucune adresse : un prénom suffit, et il ne quitte pas l'appareil.
// Un deuxième appareil de la famille peut aussi entrer ici avec le lien reçu du premier.
//
// L'accueil est une porte : un mur de zellige, une arche, et dans la nuit de l'arche une lanterne allumée. Les étapes
// qui suivent sont pour le parent, sur le plâtre clair.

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
            if step == 0 { Look.cobalt.ignoresSafeArea() } else { Look.plaster.ignoresSafeArea() }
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

    private var language: some View {
        Button {
            store.update { $0.lang = Lang.app == .fr ? .en : .fr }
        } label: {
            Label(Lang.app == .fr ? "English" : "Français", systemImage: "globe")
                .font(Look.font(14, .bold))
                .foregroundStyle(Look.ink)
                .padding(.horizontal, 13)
                .frame(height: 38)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Look.white))
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Look.night.opacity(0.35)).offset(y: 4))
        }
        .buttonStyle(Press())
    }

    private var welcome: some View {
        GeometryReader { geo in
            let top = geo.safeAreaInsets.top
            let full = geo.size.height + top + geo.safeAreaInsets.bottom
            // Le mur de zellige prend le haut de l'écran ; sur un petit écran, il laisse la place aux mots.
            let band = max(230, min(full * 0.58, full - geo.safeAreaInsets.bottom - 340))
            ZStack(alignment: .top) {
                Doorway()
                    .frame(width: geo.size.width, height: band)
                    // L'heure reste lisible : elle se pose sur une bande du même cobalt que le bas de l'écran.
                    .overlay(alignment: .top) { Look.cobalt.frame(height: top) }
                    .offset(y: -top)
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear
                        .frame(height: max(0, band - top))
                        .overlay(alignment: .topTrailing) { language.padding(.top, 10).padding(.trailing, 20) }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Brand.name)
                            .font(Look.display(56))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(tr("A parent and a child memorize the short surahs together, five minutes a day.",
                                "Un parent et son enfant mémorisent ensemble les sourates courtes, cinq minutes par jour."))
                            .font(Look.font(20, .medium))
                            .foregroundStyle(Color.white.opacity(0.88))
                            .lineSpacing(3)
                            .minimumScaleFactor(0.8)
                            .padding(.top, 8)
                            .padding(.trailing, 12)
                        Spacer(minLength: 10)
                        Text(tr("This part is for the parent.", "Cette partie est pour le parent."))
                            .font(Look.font(14, .bold))
                            .foregroundStyle(Look.saffron)
                            .padding(.bottom, 10)
                        Button(tr("Get started", "Commencer")) {
                            joining = false
                            go(1)
                        }
                        .buttonStyle(Tile(glaze: .saffron))
                        Button(tr("I have a family link", "J'ai un lien de famille")) {
                            joining = true
                            go(1)
                        }
                        .buttonStyle(Quiet(color: Color.white.opacity(0.85)))
                        .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 22)
                    .padding(.bottom, 6)
                }
            }
        }
    }

    // MARK: Les étapes du parent

    private func page<Content: View>(_ title: String, _ text: String, back: Int, next: String, ready: Bool, action: @escaping () -> Void,
                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            HStack {
                IconTile(icon: "chevron.left", label: tr("Back", "Retour"), size: 46) { go(back) }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title).font(Look.display(32)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                        Text(text).font(Look.font(16, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
                    }
                    content()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 18)
                .padding(.bottom, 22)
            }
            .scrollDismissesKeyboard(.interactively)
            Button(next, action: action)
                .buttonStyle(Tile(glaze: .cobalt))
                .disabled(!ready)
                .padding(.horizontal, 20)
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
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(choices, id: \.self) { choice in
                    let on = companion == choice
                    Button {
                        Feel.tick()
                        companion = choice
                    } label: {
                        Text(choice)
                            .font(Look.font(18, .bold))
                            .foregroundStyle(on ? Color.white : Look.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? Look.cobalt : Look.white))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Look.cobalt : Look.line, lineWidth: 1.5))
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
            // Les quatre temps : chacun sur son étoile safran.
            VStack(spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, item in
                    HStack(spacing: 14) {
                        Image(systemName: item.0)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Look.ink)
                            .frame(width: 46, height: 46)
                            .background(Khatam().fill(Look.saffron))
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
                Label(Brand.privacy, systemImage: "lock.shield.fill")
                    .font(Look.font(15, .bold))
                    .foregroundStyle(Color(hex: 0x125C3C))
                    .fixedSize(horizontal: false, vertical: true)
                Text(Brand.storage).font(Look.font(14, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
                Text(tr("The recitations play from the internet (Quran Foundation): a connection is needed to listen. The microphone is only used when your child records.",
                        "Les récitations s'écoutent par internet (Quran Foundation) : il faut une connexion pour écouter. Le micro ne sert que lorsque votre enfant s'enregistre."))
                    .font(Look.font(14, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Look.emerald.opacity(0.12)))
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
                    .font(Look.font(14, .semibold)).foregroundStyle(Look.brick).fixedSize(horizontal: false, vertical: true)
            }
            if let fault = duo.fault {
                Text(fault.message).font(Look.font(14, .semibold)).foregroundStyle(Look.brick).fixedSize(horizontal: false, vertical: true)
                if let detail = fault.detail { Text(detail).font(Look.font(12, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true) }
            }
            Text(tr("Only join a link that you sent yourself from your other device.", "Ne rejoignez qu'un lien que vous avez envoyé vous-même depuis votre autre appareil."))
                .font(Look.font(14, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// La porte de l'accueil : un mur de zellige en pleines couleurs, une arche cernée de plâtre et, dans la nuit de
/// l'arche, une lanterne allumée au bout de sa ficelle.
private struct Doorway: View {
    /// Quelques étoiles, toujours aux mêmes places (en parts de la largeur et de la hauteur de l'arche).
    private static let stars: [(x: CGFloat, y: CGFloat, r: CGFloat)] = [
        (0.24, 0.20, 1.6), (0.79, 0.15, 2.0), (0.70, 0.47, 1.4), (0.17, 0.55, 1.8),
        (0.84, 0.68, 1.5), (0.33, 0.82, 1.3), (0.76, 0.90, 1.8), (0.15, 0.93, 1.2),
    ]

    var body: some View {
        GeometryReader { geo in
            let width = min(250, geo.size.width * 0.64), height = min(geo.size.height * 0.80, width * 1.72)
            ZStack(alignment: .bottom) {
                Zellige(glaze: .bright, centered: true)
                ZStack(alignment: .bottom) {
                    // Le cadre de plâtre, puis la nuit, en retrait.
                    Arch().fill(Look.plaster)
                    Arch()
                        .fill(Look.night)
                        .overlay { night.clipShape(Arch()) }
                        .padding(.horizontal, 12)
                        .padding(.top, 12)
                }
                .frame(width: width, height: height)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }

    /// Ce qu'on voit par la porte : des étoiles, la ficelle, la lanterne.
    private var night: some View {
        GeometryReader { geo in
            let tall = min(120 / 0.62, geo.size.height * 0.52), wide = tall * 0.62
            let hang = geo.size.height * 0.27
            ForEach(Self.stars.indices, id: \.self) { i in
                let star = Self.stars[i]
                Circle()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: star.r * 2, height: star.r * 2)
                    .position(x: geo.size.width * star.x, y: geo.size.height * star.y)
            }
            Rectangle()
                .fill(Look.saffron)
                .frame(width: 2.5, height: hang + 4)
                .position(x: geo.size.width / 2, y: (hang + 4) / 2)
            LanternView(lit: true)
                .frame(width: wide, height: tall)
                .position(x: geo.size.width / 2, y: hang + tall / 2)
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
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Look.line, lineWidth: 1.5))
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
                // L'emblème choisi, sur l'étoile à sa couleur.
                EmblemView(emblem: emblem, tint: tint, size: 64)
                Field(title: tr("First name", "Prénom"), text: $name)
            }
            HStack(spacing: 6) {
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
            // Les emblèmes : des carreaux blancs, celui qu'on choisit prend l'émail de l'enfant.
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                ForEach(Look.emblems.indices, id: \.self) { i in
                    let on = emblem == i
                    Button {
                        Feel.tick()
                        emblem = i
                    } label: {
                        Image(systemName: Look.emblems[i])
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(on ? Look.tintInk(tint) : Look.ash)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? Look.tint(tint) : Look.white))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Look.tint(tint) : Look.line, lineWidth: 1.5))
                    }
                    .buttonStyle(Press())
                    .accessibilityLabel(tr("Picture \(i + 1)", "Image \(i + 1)"))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            // Les émaux : de petites étoiles pleines, celle qu'on choisit est cernée d'encre.
            HStack(spacing: 6) {
                ForEach(Look.tints.indices, id: \.self) { i in
                    let on = tint == i
                    Button {
                        Feel.tick()
                        tint = i
                    } label: {
                        Khatam()
                            .fill(Look.tints[i])
                            .frame(width: 34, height: 34)
                            .frame(width: 48, height: 48)
                            .overlay { if on { Khatam().stroke(Look.ink, lineWidth: 2.5).padding(1.5) } }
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
