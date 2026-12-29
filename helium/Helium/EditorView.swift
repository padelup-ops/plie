import SwiftUI

// La fiche d'un traitement : son allure, ses heures, son rythme, sa composition, son stock.

struct EditorView: View {
    var id: UUID?
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = Treatment()
    @State private var loaded = false
    @State private var gone: [DoseTime] = []
    @State private var asking = false
    @FocusState private var focus: String?

    private var valid: Bool { !draft.name.trimmingCharacters(in: .whitespaces).isEmpty && !draft.times.isEmpty && (draft.rhythm.kind != .weekdays || !draft.rhythm.weekdays.isEmpty) }

    var body: some View {
        NavigationStack {
            Form {
                look
                times
                rhythm
                composition
                stock
                Section {
                    Toggle(L("Me rappeler chaque prise"), isOn: $draft.reminders)
                } header: { Text(L("Rappels")) } footer: {
                    Text(L("Suivez votre ordonnance et la notice : Hélium ne vérifie ni les doses ni les interactions."))
                }
                if id != nil {
                    Section { Button(L("Retirer ce traitement"), role: .destructive) { asking = true } }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(white: 0.955))
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(id == nil ? L("Nouveau traitement") : L("Modifier"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Abandonner"), systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly) }
                ToolbarItem(placement: .confirmationAction) { Button(L("Enregistrer")) { save() }.fontWeight(.semibold).disabled(!valid) }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button(L("OK")) { focus = nil } }
            }
            .confirmationDialog(LF("Retirer %@ ?", draft.name), isPresented: $asking, titleVisibility: .visible) {
                Button(L("Retirer"), role: .destructive) { if let id { store.remove(id) }; dismiss() }
                Button(L("Garder"), role: .cancel) {}
            } message: { Text(L("Les prises déjà notées restent dans l’historique.")) }
        }
        .tint(Look.ink)
        .onAppear(perform: load)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let id, let t = store.treatments.first(where: { $0.id == id }) {
            draft = t
            // Les heures retirées restent pour les jours passés, mais ne se montrent plus ici.
            gone = t.times.filter { $0.until != nil }
            draft.times = t.times.filter { $0.until == nil }
        } else {
            draft.start = Day.today
            let hour = Day.calendar.component(.hour, from: Clock.now)
            draft.times = [DoseTime(minutes: min(23, hour + 1) * 60)]
            draft.tint = [.yellow, .blue, .red, .green, .purple, .amber, .teal, .pink][store.treatments.count % 8]
        }
    }

    private func save() {
        var t = draft
        t.times = draft.times + gone
        t.components = draft.components.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        if let end = t.end, end < t.start { t.end = t.start }
        store.save(t)
        Feel.success()
        if t.reminders && store.settings.reminders { Notify.ask(store) }
        dismiss()
    }

    // MARK: L'allure

    private var look: some View {
        Section {
            VStack(spacing: 4) {
                TurningPill(treatment: draft).frame(height: 150)
                TextField(L("Nom du traitement"), text: $draft.name)
                    .font(.system(size: 28, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .focused($focus, equals: "nom")
                    .submitLabel(.done)
                TextField(L("Note, par exemple « prescrit en mars »"), text: $draft.note)
                    .font(.system(size: 16)).foregroundStyle(Look.grey)
                    .multilineTextAlignment(.center)
                    .focused($focus, equals: "note")
                    .submitLabel(.done)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(PillShape.allCases) { s in
                        Button {
                            withAnimation(.spring(duration: 0.3)) { draft.shape = s }
                            Feel.press(0.4)
                        } label: {
                            VStack(spacing: 4) {
                                PillView(sample(s), height: 40).frame(width: 52, height: 46)
                                Text(s.label).font(.system(size: 12, weight: draft.shape == s ? .semibold : .regular)).foregroundStyle(draft.shape == s ? Look.ink : Look.grey)
                            }
                            .frame(width: 92, height: 80)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(draft.shape == s ? Color(white: 0.93) : .clear))
                        }
                        .buttonStyle(Press())
                        .accessibilityLabel(L("Forme") + ", " + s.label)
                        .accessibilityAddTraits(draft.shape == s ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 14)
            }
            .scrollIndicators(.hidden)
            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))

            swatches(draft.shape == .capsule ? L("Couleur du corps") : L("Couleur"), $draft.tint)
            if draft.shape == .capsule { swatches(L("Couleur du bouchon"), $draft.tint2) }
        }
    }

    private func sample(_ s: PillShape) -> Treatment { var t = draft; t.shape = s; return t }

    private func swatches(_ title: String, _ value: Binding<PillTint>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 13)).foregroundStyle(Look.grey).padding(.horizontal, 20)
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(PillTint.allCases) { c in
                        Button {
                            value.wrappedValue = c
                            Feel.press(0.4)
                        } label: {
                            Circle().fill(c.color)
                                .overlay(Circle().strokeBorder(.black.opacity(c == .white ? 0.14 : 0.05), lineWidth: 1))
                                .frame(width: 34, height: 34)
                                .padding(4)
                                .overlay(Circle().strokeBorder(Look.ink, lineWidth: value.wrappedValue == c ? 2 : 0))
                        }
                        .buttonStyle(Press())
                        .accessibilityLabel(title + ", " + c.label)
                        .accessibilityAddTraits(value.wrappedValue == c ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
        }
        .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 12, trailing: 0))
    }

    // MARK: Les heures

    private var times: some View {
        Section(L("Heures de prise")) {
            ForEach($draft.times) { $t in
                VStack(spacing: 6) {
                    HStack {
                        DatePicker(L("Heure prévue"), selection: clock($t.minutes), displayedComponents: .hourAndMinute).labelsHidden()
                        Spacer()
                        Picker(L("Moment"), selection: $t.moment) { ForEach(Moment.allCases) { Text($0.label).tag($0) } }
                            .labelsHidden()
                    }
                    HStack {
                        Stepper(LF("Quantité : %d", t.count), value: $t.count, in: 1...12)
                        if draft.times.count > 1 {
                            Button { withAnimation { draft.times.removeAll { $0.id == t.id } } } label: {
                                Image(systemName: "trash").foregroundStyle(Look.grey).frame(width: 36, height: 36)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(L("Retirer cette heure"))
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            if draft.times.count < 8 {
                Button(L("Ajouter une heure"), systemImage: "plus") {
                    let last = draft.times.last?.minutes ?? 8 * 60
                    withAnimation { draft.times.append(DoseTime(minutes: (last + 6 * 60) % 1_440)) }
                }
            }
        }
    }

    private func clock(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(get: { Day.date(Day.today, minutes.wrappedValue) }, set: { d in
            let c = Day.calendar.dateComponents([.hour, .minute], from: d)
            minutes.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        })
    }

    private func date(_ day: Binding<Int>) -> Binding<Date> {
        Binding(get: { Day.noon(day.wrappedValue) }, set: { day.wrappedValue = Day.key(of: $0) })
    }

    // MARK: Le rythme

    private var rhythm: some View {
        Section(L("Rythme")) {
            Picker(L("Rythme"), selection: $draft.rhythm.kind) {
                Text(L("Tous les jours")).tag(Rhythm.Kind.daily)
                Text(L("Certains jours")).tag(Rhythm.Kind.weekdays)
                Text(L("Tous les X jours")).tag(Rhythm.Kind.interval)
            }
            if draft.rhythm.kind == .weekdays {
                HStack(spacing: 6) {
                    ForEach(TreatmentsView.weekdays(), id: \.self) { w in
                        let on = draft.rhythm.weekdays.contains(w)
                        Button {
                            if on { draft.rhythm.weekdays.removeAll { $0 == w } } else { draft.rhythm.weekdays.append(w) }
                            Feel.press(0.4)
                        } label: {
                            Text(TreatmentsView.short(w)).font(.system(size: 13, weight: .medium))
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .foregroundStyle(on ? .white : Look.ink)
                                .frame(maxWidth: .infinity).frame(height: 38)
                                .background(Capsule().fill(on ? Look.ink : Look.button))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            if draft.rhythm.kind == .interval {
                Stepper(LF("Tous les %d jours", draft.rhythm.interval), value: $draft.rhythm.interval, in: 2...60)
            }
            DatePicker(L("Début"), selection: date($draft.start), displayedComponents: .date)
            Toggle(L("Date de fin"), isOn: Binding(get: { draft.end != nil }, set: { on in
                withAnimation { draft.end = on ? Day.add(max(draft.start, Day.today), 30) : nil }
            }))
            if draft.end != nil {
                DatePicker(L("Fin"), selection: date(Binding(get: { draft.end ?? draft.start }, set: { draft.end = $0 })),
                           in: Day.noon(draft.start)..., displayedComponents: .date)
            }
        }
    }

    // MARK: La composition

    private var composition: some View {
        Section {
            ForEach($draft.components) { $c in
                let index = draft.components.firstIndex { $0.id == c.id } ?? 0
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        BeadDot(index: index, size: 13)
                        TextField(L("Composant"), text: $c.name).focused($focus, equals: "c\(c.id)")
                        Button { withAnimation { draft.components.removeAll { $0.id == c.id } } } label: {
                            Image(systemName: "minus.circle").foregroundStyle(Look.grey)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(L("Retirer") + " " + c.name)
                    }
                    let found = focus == "c\(c.id)" ? Nutrient.suggestions(c.name) : []
                    if !found.isEmpty {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(found, id: \.self) { s in
                                    Button(s) { c.name = s; focus = "q\(c.id)" }
                                        .font(.system(size: 14, weight: .medium))
                                        .padding(.horizontal, 12).frame(height: 32)
                                        .background(Capsule().fill(Look.button))
                                        .buttonStyle(.plain)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                    HStack {
                        NumberField(value: $c.amount, focus: $focus, key: "q\(c.id)")
                            .keyboardType(.decimalPad)
                            .frame(width: 90)
                            .accessibilityLabel(L("Quantité"))
                        Picker(L("Unité"), selection: $c.unit) { ForEach(Unit.allCases) { Text($0.label).tag($0) } }
                            .labelsHidden().fixedSize()
                        Spacer()
                        if let p = Composition([c], store.settings.reference).reference(0) {
                            Text(Show.percent(p)).foregroundStyle(Look.grey).monospacedDigit()
                        }
                    }
                    .padding(.leading, 23)
                }
                .padding(.vertical, 4)
            }
            if draft.components.count < 4 {
                Button(L("Ajouter un composant"), systemImage: "plus") {
                    let new = Component()
                    withAnimation { draft.components.append(new) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focus = "c\(new.id)" }
                }
            }
        } header: { Text(L("Composition")) } footer: {
            Text(L("Recopiez les quantités de l’étiquette, pour une unité. Quatre composants au plus."))
        }
    }

    // MARK: Le stock

    private var stock: some View {
        Section(L("Stock")) {
            Toggle(L("Suivre le stock"), isOn: Binding(get: { draft.stock != nil }, set: { on in withAnimation { draft.stock = on ? 30 : nil } }))
            if draft.stock != nil {
                HStack {
                    Text(L("Il en reste"))
                    Spacer()
                    NumberField(value: Binding(get: { Double(draft.stock ?? 0) }, set: { draft.stock = Int(clamp($0, 0, 9_999)) }), focus: $focus, key: "stock")
                        .keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 90)
                }
                Stepper(value: $draft.stockAlert, in: 1...60) {
                    HStack { Text(L("Prévenir à")); Spacer(); Text("\(draft.stockAlert)").foregroundStyle(Look.grey).monospacedDigit() }
                }
            }
        }
    }
}

/// Un nombre, lu à chaque frappe : rien n'est perdu si l'on enregistre sans quitter le champ. Virgule ou point.
struct NumberField: View {
    @Binding var value: Double
    var focus: FocusState<String?>.Binding
    var key: String
    @State private var text = ""

    var body: some View {
        TextField("0", text: $text)
            .focused(focus, equals: key)
            .onAppear { if value != 0 { text = NumberField.write(value) } }
            .onChange(of: text) { _, new in value = NumberField.read(new) }
    }

    static func read(_ s: String) -> Double {
        let v = Double(s.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." }) ?? 0
        return v.isFinite ? min(v, 9_999_999) : 0
    }
    static func write(_ v: Double) -> String {
        let f = NumberFormatter()
        f.locale = Lang.locale
        f.usesGroupingSeparator = false
        f.maximumFractionDigits = 4
        return f.string(from: NSNumber(value: v)) ?? "\(v)"
    }
}

extension Composition {
    /// Le pourcentage d'un composant, seulement s'il vient des apports de référence.
    func reference(_ i: Int) -> Double? { usesReference && parts.indices.contains(i) ? parts[i].percent : nil }
}

/// La pilule en grand, qui tourne doucement sur elle-même.
struct TurningPill: View {
    var treatment: Treatment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let born = Date()

    var body: some View {
        let s = treatment.shape
        let radius = s.half > 0 ? 34.0 : s == .drop ? 36 : 54
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduceMotion || Launch.shot != nil)) { time in
            let t = reduceMotion || Launch.shot != nil ? 0.9 : time.date.timeIntervalSince(born)
            PillView(shape: s, tint: treatment.tint, tint2: treatment.tint2, radius: radius,
                     axes: Axes(0.42 + 0.20 * sin(t * 0.8), 0.46 * sin(t * 0.62), (s == .drop ? 0.1 : s.half > 0 ? -0.36 : 0.42) + 0.10 * sin(t * 0.5)))
        }
        .frame(maxWidth: .infinity)
    }
}
