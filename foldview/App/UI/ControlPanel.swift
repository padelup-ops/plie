import SwiftUI

/// Les pages du panneau de réglages.
enum PanelPage: String, CaseIterable, Identifiable {
    case decor, clock, timer, photos, models, focus, living, night, shop, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .decor: return T("Décor", "Room")
        case .clock: return T("Horloge", "Clock")
        case .timer: return T("Minuteur", "Timer")
        case .photos: return T("Photos", "Photos")
        case .models: return T("Objets 3D", "3D objects")
        case .focus: return T("Concentration", "Focus")
        case .living: return T("Pièce vivante", "Living room")
        case .night: return T("Nuit", "Night")
        case .shop: return T("Boutique", "Shop")
        case .settings: return T("Réglages", "Settings")
        }
    }

    var symbol: String {
        switch self {
        case .decor: return "square.split.bottomrightquarter"
        case .clock: return "clock"
        case .timer: return "timer"
        case .photos: return "photo.on.rectangle.angled"
        case .models: return "cube"
        case .focus: return "brain.head.profile"
        case .living: return "cloud.sun"
        case .night: return "moon.stars"
        case .shop: return "bag"
        case .settings: return "slider.horizontal.3"
        }
    }
}

/// Le panneau de réglages : une rangée d'onglets, puis la page choisie. Sur un écran d'un seul tenant il s'ouvre en
/// feuille, en bas, pour laisser voir la pièce ; sur l'iPhone Duo à moitié plié il occupe la moitié posée sur le bureau.
struct ControlPanel: View {
    @Bindable var model: AppModel

    var body: some View {
        let page = model.panel ?? .decor
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(PanelPage.allCases) { item in
                                Button {
                                    model.panel = item
                                } label: {
                                    Label(item.title, systemImage: item.symbol)
                                        .labelStyle(.titleAndIcon)
                                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .foregroundStyle(item == page ? Ink.night : Ink.text)
                                        .background(item == page ? AnyShapeStyle(Ink.glow) : AnyShapeStyle(Color.white.opacity(0.08)), in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .id(item)
                                .accessibilityAddTraits(item == page ? .isSelected : [])
                            }
                        }
                        .padding(.leading, 14)
                        .padding(.trailing, 6)
                    }
                    .onChange(of: page, initial: true) { _, new in
                        withAnimation { proxy.scrollTo(new, anchor: .center) }
                    }
                }
                Button {
                    model.panel = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Ink.text)
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 12)
                .accessibilityLabel(T("Fermer", "Close"))
            }
            .padding(.top, 14)
            .padding(.bottom, 8)

            Group {
                switch page {
                case .decor: DecorPage(model: model)
                case .clock: ClockPage(model: model)
                case .timer: TimerPage(desk: model.timer, shop: model.shop, arranger: model.arranger)
                case .photos: PhotosPage(desk: model.photos, shop: model.shop, arranger: model.arranger)
                case .models: ModelsPage(desk: model.models, shop: model.shop, arranger: model.arranger)
                case .focus: FocusPage(desk: model.focus, shop: model.shop, arranger: model.arranger)
                case .living: LivingPage(desk: model.living, shop: model.shop, arranger: model.arranger)
                case .night: NightPage(desk: model.night, shop: model.shop)
                case .shop: ShopPage(shop: model.shop)
                case .settings: SettingsPage(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .preferredColorScheme(.dark)
        .tint(Ink.glow)
        .sheet(isPresented: Binding(get: { model.shop.showPaywall }, set: { model.shop.showPaywall = $0 })) {
            PaywallView(shop: model.shop)
        }
    }
}

// MARK: - Des briques communes aux pages

/// Une vignette à choisir dans une grille : un décor, une horloge, un style de cadre.
struct ChoiceTile: View {
    let title: String
    let symbol: String
    let selected: Bool
    /// Affiche un cadenas : il faut un achat.
    var locked = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 24, weight: .medium))
                    .frame(height: 30)
                Text(title)
                    .font(.system(.footnote, design: .rounded, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(selected ? Ink.night : Ink.text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(selected ? AnyShapeStyle(Ink.glow) : AnyShapeStyle(Color.white.opacity(0.08)),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Ink.warn)
                        .padding(7)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(locked ? T("\(title), à débloquer", "\(title), locked") : title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Une grille de vignettes, dans une section de formulaire.
struct ChoiceGrid<Item: Identifiable, Tile: View>: View {
    let items: [Item]
    @ViewBuilder let tile: (Item) -> Tile

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 10)], spacing: 10) {
            ForEach(items) { item in tile(item) }
        }
        .listRowInsets(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
        .listRowBackground(Color.clear)
    }
}

/// Un curseur avec son titre et sa valeur.
struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(text).monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: $value, in: range)
                .accessibilityLabel(title)
                .accessibilityValue(text)
        }
    }
}

// MARK: - Décor

struct DecorPage: View {
    @Bindable var model: AppModel

    var body: some View {
        @Bindable var light = model.light
        Form {
            Section {
                ChoiceGrid(items: Catalog.baseDecors + Catalog.packs.flatMap(\.decors)) { entry in
                    ChoiceTile(title: entry.name, symbol: entry.symbol, selected: entry.id == model.decorID,
                               locked: !model.shop.allows(entry.access)) {
                        model.chooseDecor(entry)
                    }
                }
            }
            Section {
                AquariumRow(desk: model.aquarium, arranger: model.arranger)
                CompanionRow(desk: model.companion, arranger: model.arranger)
            } header: {
                Text(T("Dans la pièce", "In the room"))
            }
            Section {
                LabeledSlider(title: T("Intensité", "Brightness"), value: $light.intensity, range: 0.3...1.6,
                              text: "× " + light.intensity.formatted(.number.precision(.fractionLength(1))))
                LabeledSlider(title: T("Direction", "Direction"),
                              value: Binding(get: { light.direction ?? Double(light.mood.azimuth) * 180 / .pi }, set: { light.direction = $0 }),
                              range: -80...80,
                              text: light.direction.map { "\(Int($0.rounded()))°" } ?? T("du décor", "from the room"))
                LabeledSlider(title: T("Chaleur", "Warmth"), value: $light.warmth, range: -0.5...0.5,
                              text: light.warmth.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false))))
                Button(T("Lumière du décor", "Room's own light")) {
                    light.intensity = 1
                    light.direction = nil
                    light.warmth = 0
                }
            } header: {
                Text(T("Lumière", "Light"))
            }
        }
        .scrollContentBackground(.hidden)
    }
}

// MARK: - Horloge

struct ClockPage: View {
    @Bindable var model: AppModel

    var body: some View {
        @Bindable var clock = model.clock
        Form {
            Section {
                ChoiceGrid(items: Catalog.clocks) { entry in
                    ChoiceTile(title: entry.name, symbol: entry.symbol, selected: entry.id == clock.styleID && clock.visible,
                               locked: !model.shop.allows(entry.access)) {
                        if !clock.visible { clock.visible = true }
                        clock.choose(entry)
                    }
                }
            }
            Section {
                Toggle(T("Afficher l'horloge", "Show the clock"), isOn: $clock.visible)
                Toggle(T("Afficher la date", "Show the date"), isOn: $clock.options.showDate)
                Toggle(T("Format 24 heures", "24-hour time"), isOn: $clock.options.use24Hour)
                Toggle(T("Afficher les secondes", "Show seconds"), isOn: $clock.options.showSeconds)
            }
            Section {
                Button(T("Déplacer, agrandir, tourner", "Move, resize, turn")) {
                    model.arranger.begin(ClockDesk.key, title: T("L'horloge", "The clock"))
                }
                .disabled(!clock.visible)
            } footer: {
                Text(T("Glisse l'horloge sur le sol, pince pour changer sa taille, tourne deux doigts pour l'orienter.",
                       "Drag the clock across the floor, pinch to resize it, twist two fingers to turn it."))
            }
        }
        .scrollContentBackground(.hidden)
    }
}
