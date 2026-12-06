import SwiftUI

/// La page « Nuit » du panneau : l'interrupteur du mode nuit, la programmation, les sons pour dormir et le réveil
/// progressif. Elle se lit dans le noir : toute la page est teintée (aucun blanc pur), et vire au rouge quand le
/// mode nuit est en marche.
struct NightPage: View {
    @Bindable var desk: NightDesk
    let shop: Shop

    /// La couleur d'accent de la page : une braise, à la place du bleu vif du reste du panneau.
    static let ember = Color(red: 1, green: 0.62, blue: 0.36)
    /// Les teintes qui multiplient toute la page : chaude le jour, rouge quand le mode nuit est en marche.
    private static let dusk = Color(red: 1, green: 0.9, blue: 0.82)
    private static let dark = Color(red: 1, green: 0.52, blue: 0.42)

    /// Les vignettes de son : « Silence » (identifiant vide), puis les ambiances.
    private static let sounds: [SoundEntry] =
        [SoundEntry(id: "", name: T("Silence", "Silence"), symbol: "speaker.slash")] + SoundBox.ambiences

    var body: some View {
        let pro: Bool = shop.allows(.pro)
        Form {
            Section {
                mainSwitch(pro: pro)
            } footer: {
                if !pro {
                    Text(T("Le mode nuit fait partie de FoldView Pro.", "Night mode is part of FoldView Pro."))
                }
            }

            Section {
                Toggle(T("Luminosité au minimum", "Screen at minimum brightness"), isOn: $desk.dimScreen)
                Toggle(T("Programmation automatique", "Automatic schedule"), isOn: autoBinding)
                if desk.autoSchedule {
                    DatePicker(T("Début", "Starts"), selection: startBinding, displayedComponents: .hourAndMinute)
                    DatePicker(T("Fin", "Ends"), selection: endBinding, displayedComponents: .hourAndMinute)
                }
            }

            Section {
                ChoiceGrid(items: NightPage.sounds) { entry in
                    ChoiceTile(title: entry.name, symbol: entry.symbol, selected: entry.id == (desk.ambienceID ?? ""),
                               locked: !pro) {
                        choose(entry)
                    }
                }
            } header: {
                Text(T("Sons pour dormir", "Sleep sounds"))
            }

            Section {
                LabeledSlider(title: T("Volume", "Volume"), value: $desk.ambienceVolume, range: 0...1,
                              text: "\(Int((desk.ambienceVolume * 100).rounded())) %")
                VStack(alignment: .leading, spacing: 8) {
                    Text(T("Arrêt après (minutes)", "Stop after (minutes)"))
                    timerPills
                }
                .padding(.vertical, 2)
                playback
            }

            Section {
                Toggle(T("Réveil progressif", "Gentle wake-up"), isOn: $desk.gentleWake)
            } footer: {
                Text(wakeText)
            }
        }
        .scrollContentBackground(.hidden)
        .tint(NightPage.ember)
        .colorMultiply(desk.active ? NightPage.dark : NightPage.dusk)
        .animation(.easeInOut(duration: 0.6), value: desk.active)
        .onAppear { desk.refreshAlarm() }
    }

    // MARK: L'interrupteur

    /// Le grand interrupteur du mode nuit. Sans « Pro », un cadenas : le toucher ouvre la page d'achat.
    private func mainSwitch(pro: Bool) -> some View {
        Button {
            desk.toggle()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: desk.active ? "moon.stars.fill" : "moon.stars")
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(desk.active ? NightPage.ember : Ink.text)
                    .frame(width: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(T("Mode nuit", "Night mode"))
                        .font(.system(.title3, weight: .bold))
                        .foregroundStyle(Ink.text)
                    Text(status)
                        .font(.footnote)
                        .foregroundStyle(Ink.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if pro {
                    Toggle("", isOn: .constant(desk.active))
                        .labelsHidden()
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Ink.warn)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .background(Color.white.opacity(desk.active ? 0.13 : 0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(NightPage.ember.opacity(desk.active ? 0.9 : 0), lineWidth: 1.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10))
        .listRowBackground(Color.clear)
        .accessibilityLabel(pro ? T("Mode nuit", "Night mode") : T("Mode nuit, à débloquer", "Night mode, locked"))
        .accessibilityValue(desk.active ? T("en marche", "on") : T("éteint", "off"))
    }

    /// Ce que fait le mode nuit en ce moment, en une ligne.
    private var status: String {
        if !shop.allows(.pro) {
            return T("Lumière rouge très douce, écran au minimum, sons pour dormir, réveil progressif.",
                     "A very soft red light, a dimmed screen, sleep sounds and a gentle wake-up.")
        }
        if desk.waking { return T("Réveil en cours : la lumière monte.", "Waking up: the light is rising.") }
        if desk.active {
            guard desk.autoSchedule else { return T("En marche", "On") }
            let end: String = NightPage.time(hour: desk.endHour, minute: desk.endMinute)
            return T("En marche jusqu'à \(end)", "On until \(end)")
        }
        guard desk.autoSchedule else {
            return T("Lumière rouge très douce pour la nuit", "A very soft red light for the night")
        }
        let start: String = NightPage.time(hour: desk.startHour, minute: desk.startMinute)
        return T("S'allume tout seul à \(start)", "Turns on by itself at \(start)")
    }

    // MARK: La programmation

    /// La programmation fait partie de « Pro » : sans lui, l'allumer ouvre la page d'achat.
    private var autoBinding: Binding<Bool> {
        Binding(get: { desk.autoSchedule },
                set: { on in
                    if !on {
                        desk.autoSchedule = false
                    } else if shop.require(.pro) {
                        desk.autoSchedule = true
                    }
                })
    }

    private var startBinding: Binding<Date> {
        Binding(get: { NightPage.date(hour: desk.startHour, minute: desk.startMinute) },
                set: { new in
                    let parts: DateComponents = Calendar.current.dateComponents([.hour, .minute], from: new)
                    desk.startHour = parts.hour ?? 22
                    desk.startMinute = parts.minute ?? 30
                })
    }

    private var endBinding: Binding<Date> {
        Binding(get: { NightPage.date(hour: desk.endHour, minute: desk.endMinute) },
                set: { new in
                    let parts: DateComponents = Calendar.current.dateComponents([.hour, .minute], from: new)
                    desk.endHour = parts.hour ?? 7
                    desk.endMinute = parts.minute ?? 0
                })
    }

    // MARK: Les sons pour dormir

    /// Choisir un son le lance tout de suite ; « Silence » l'arrête.
    private func choose(_ entry: SoundEntry) {
        guard shop.require(.pro) else { return }
        if entry.id.isEmpty {
            desk.ambienceID = nil
            desk.stopAmbience()
        } else {
            desk.ambienceID = entry.id
            desk.playAmbience()
        }
    }

    /// La minuterie d'arrêt, en pastilles.
    private var timerPills: some View {
        HStack(spacing: 6) {
            ForEach(NightDesk.sleepTimers, id: \.self) { minutes in
                let selected: Bool = desk.sleepTimerMinutes == minutes
                Button {
                    desk.sleepTimerMinutes = minutes
                } label: {
                    Text(minutes == 0 ? "∞" : "\(minutes)")
                        .font(.system(.subheadline, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(selected ? Ink.night : Ink.text)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(selected ? AnyShapeStyle(NightPage.ember) : AnyShapeStyle(Color.white.opacity(0.08)), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(minutes == 0 ? T("Sans arrêt", "No sleep timer") : T("\(minutes) minutes", "\(minutes) minutes"))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    /// Lecture et arrêt du son, et le temps qu'il lui reste.
    private var playback: some View {
        HStack(spacing: 12) {
            Button {
                if desk.ambiencePlaying { desk.stopAmbience() } else { desk.playAmbience() }
            } label: {
                Image(systemName: desk.ambiencePlaying ? "stop.fill" : "play.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Ink.night)
                    .frame(width: 36, height: 36)
                    .background(NightPage.ember.opacity(desk.ambienceID == nil ? 0.35 : 1), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(desk.ambienceID == nil)
            .accessibilityLabel(desk.ambiencePlaying ? T("Arrêter le son", "Stop the sound") : T("Lancer le son", "Play the sound"))

            if desk.ambiencePlaying {
                if let end = desk.ambienceEndsAt {
                    TimelineView(.periodic(from: Date(), by: 1)) { context in
                        Text(T("Arrêt dans ", "Stops in ") + NightPage.countdown(from: context.date, to: end))
                            .monospacedDigit()
                    }
                } else {
                    Text(T("Joue sans arrêt", "Plays until you stop it"))
                }
            } else {
                Text(desk.ambienceID == nil ? T("Silence", "Silence") : T("À l'arrêt", "Stopped"))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Le réveil progressif

    private var wakeText: String {
        guard desk.gentleWake else {
            return T("La lumière et des chants d'oiseaux peuvent monter doucement avant ton alarme.",
                     "Light and birdsong can rise gently before your alarm.")
        }
        guard let alarm = desk.alarm else {
            return T("Règle une alarme dans Minuteur", "Set an alarm in Timer")
        }
        let time: String = NightPage.time(alarm)
        return T("La lumière monte 10 minutes avant ton alarme de \(time)",
                 "The light rises 10 minutes before your \(time) alarm")
    }

    // MARK: Les heures

    /// « 7:00 » en français, « 7:00 AM » en anglais.
    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: Lang.french ? "fr_FR" : "en_US")
        formatter.dateFormat = Lang.french ? "H:mm" : "h:mm a"
        return formatter
    }()

    private static func time(_ date: Date) -> String {
        timeFormatter.string(from: date)
    }

    private static func time(hour: Int, minute: Int) -> String {
        time(date(hour: hour, minute: minute))
    }

    /// Aujourd'hui, à cette heure : ce que les `DatePicker` d'heure manipulent.
    private static func date(hour: Int, minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }

    /// Le temps qui reste, « 24:13 » ou « 1:05:00 ».
    private static func countdown(from now: Date, to end: Date) -> String {
        let left: Int = max(0, Int(end.timeIntervalSince(now).rounded(.up)))
        let hours: Int = left / 3600
        let minutes: Int = (left % 3600) / 60
        let seconds: Int = left % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, seconds) }
        return String(format: "%d:%02d", minutes, seconds)
    }
}
