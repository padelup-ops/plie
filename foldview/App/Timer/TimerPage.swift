import Foundation
import Observation
import SwiftUI

/// La page « Minuteur » du panneau : le minuteur, l'alarme, la sonnerie et l'effet de fin.
/// Quand ça sonne, un bandeau en tête de page permet d'arrêter (et, pour l'alarme, de répéter dans neuf minutes).
struct TimerPage: View {
    @Bindable var desk: TimerDesk
    let shop: Shop
    let arranger: Arranger

    /// Les durées rapides, en minutes.
    private static let quick: [Int] = [1, 3, 5, 10, 15, 25, 45]

    var body: some View {
        Form {
            if let ringing = desk.ringing {
                Section {
                    banner(ringing)
                }
            }
            timerSection
            alarmSection
            soundSection
            effectSection
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: Ça sonne

    private func banner(_ ringing: Ringing) -> some View {
        let alarm: Bool = ringing == .alarm
        let title: String = alarm ? T("C'est l'heure !", "It's time!") : T("Le minuteur est terminé", "The timer is done")
        return VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: alarm ? "alarm.fill" : "bell.fill")
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(Ink.warn)
            HStack(spacing: 10) {
                Button {
                    desk.stopRinging()
                } label: {
                    Text(T("Arrêter", "Stop"))
                        .font(.system(.headline, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .tint(Ink.warn)
                .foregroundStyle(Ink.night)
                if alarm {
                    Button {
                        desk.snooze()
                    } label: {
                        Text(T("Répéter dans 9 min", "Snooze 9 min"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: Le minuteur

    @ViewBuilder
    private var timerSection: some View {
        let active: Bool = desk.isRunning || desk.isPaused
        Section {
            readout
            if !active {
                quickRow
                Stepper(T("Heures", "Hours") + " : \(hours.wrappedValue)", value: hours, in: 0...23)
                Stepper(T("Minutes", "Minutes") + " : \(minutes.wrappedValue)", value: minutes, in: 0...59)
            }
            buttons(active: active)
            if desk.countdownShown {
                Button(T("Déplacer le compte à rebours", "Move the countdown")) {
                    arranger.begin(TimerDesk.countdownKey, title: T("Le compte à rebours", "The countdown"))
                }
            }
        } header: {
            Text(T("Minuteur", "Timer"))
        } footer: {
            if desk.notificationsDenied {
                Text(T("Les notifications sont refusées : le minuteur et l'alarme ne sonneront que si l'app est à l'écran. Tu peux les autoriser dans Réglages.",
                       "Notifications are off: the timer and the alarm will only ring while the app is on screen. You can allow them in Settings."))
            }
        }
    }

    /// Le temps restant, en direct. Les battements sont calés sur la fin du minuteur : les chiffres changent en même
    /// temps que ceux du compte à rebours de la pièce.
    private var readout: some View {
        let anchor: Date = desk.endsAt.map { $0.addingTimeInterval(-86_400) } ?? Date()
        return TimelineView(.periodic(from: anchor, by: 1)) { context in
            let left: TimeInterval = desk.remaining(at: context.date)
            Text(TimerPage.clock(left))
                .font(.system(size: 46, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(desk.isPaused ? Ink.dim : Ink.text)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(T("Temps restant", "Time left"))
                .accessibilityValue(TimerPage.clock(left))
        }
        .listRowBackground(Color.clear)
    }

    private var quickRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(TimerPage.quick, id: \.self) { length in
                    let chosen: Bool = Int(desk.duration.rounded()) == length * 60
                    Button {
                        desk.duration = TimeInterval(length * 60)
                    } label: {
                        Text(verbatim: "\(length) min")
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(chosen ? Ink.night : Ink.text)
                            .background(chosen ? AnyShapeStyle(Ink.glow) : AnyShapeStyle(Color.white.opacity(0.08)), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            .padding(.horizontal, 10)
        }
        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
        .listRowBackground(Color.clear)
    }

    private func buttons(active: Bool) -> some View {
        let title: String
        let symbol: String
        if desk.isRunning {
            title = T("Pause", "Pause")
            symbol = "pause.fill"
        } else if desk.isPaused {
            title = T("Reprendre", "Resume")
            symbol = "play.fill"
        } else {
            title = T("Démarrer", "Start")
            // Le minuteur fait partie de « Pro » : sans lui, le bouton ouvre la page d'achat.
            symbol = shop.allows(.pro) ? "play.fill" : "lock.fill"
        }
        return HStack(spacing: 10) {
            Button {
                if desk.isRunning {
                    desk.pause()
                } else if desk.isPaused {
                    desk.resume()
                } else {
                    desk.start()
                }
            } label: {
                Label(title, systemImage: symbol)
                    .font(.system(.headline, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(Ink.night)
            if active {
                Button(role: .destructive) {
                    desk.cancel()
                } label: {
                    Text(T("Annuler", "Cancel"))
                        .padding(.vertical, 5)
                }
                .buttonStyle(.bordered)
            }
        }
        .listRowInsets(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10))
        .listRowBackground(Color.clear)
    }

    /// Les heures et les minutes de la durée choisie. Jamais moins d'une minute.
    private var hours: Binding<Int> {
        Binding(get: { Int(desk.duration) / 3600 },
                set: { desk.duration = TimerPage.length(hours: $0, minutes: (Int(desk.duration) % 3600) / 60) })
    }

    private var minutes: Binding<Int> {
        Binding(get: { (Int(desk.duration) % 3600) / 60 },
                set: { desk.duration = TimerPage.length(hours: Int(desk.duration) / 3600, minutes: $0) })
    }

    private static func length(hours: Int, minutes: Int) -> TimeInterval {
        TimeInterval(max(60, hours * 3600 + minutes * 60))
    }

    /// « 05:00 », « 1:05:00 ». La seconde entamée compte, comme sur le compte à rebours de la pièce.
    static func clock(_ time: TimeInterval) -> String {
        let whole: Double = (time - 0.05).rounded(.up)
        let seconds: Int = Int(min(359_999, max(0, whole)))
        let h: Int = seconds / 3600
        let m: Int = (seconds % 3600) / 60
        let s: Int = seconds % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }

    // MARK: L'alarme

    @ViewBuilder
    private var alarmSection: some View {
        Section {
            Toggle(T("Alarme", "Alarm"), isOn: $desk.alarmEnabled)
            DatePicker(T("Heure", "Time"), selection: $desk.alarmTime, displayedComponents: .hourAndMinute)
            Toggle(T("Tous les jours", "Every day"), isOn: $desk.alarmRepeats)
            if let next = desk.nextAlarmDate {
                LabeledContent(T("Prochaine sonnerie", "Next ring"), value: TimerPage.dayAndTime(next))
            }
        } header: {
            Text(T("Alarme", "Alarm"))
        } footer: {
            Text(T("App à l'écran, l'alarme sonne jusqu'à ce que tu l'arrêtes. App fermée, elle passe par une notification, qui sonne trente secondes au plus.",
                   "With the app on screen, the alarm rings until you stop it. With the app closed, it comes as a notification, which rings for thirty seconds at most."))
        }
    }

    /// « Aujourd'hui à 07:30 », « Demain à 07:30 ».
    private static func dayAndTime(_ date: Date) -> String {
        let time: String = date.formatted(date: .omitted, time: .shortened)
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return T("Aujourd'hui à \(time)", "Today at \(time)") }
        if calendar.isDateInTomorrow(date) { return T("Demain à \(time)", "Tomorrow at \(time)") }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    // MARK: La sonnerie et l'effet de fin

    @ViewBuilder
    private var soundSection: some View {
        Section {
            ForEach(SoundBox.alarms) { entry in
                let chosen: Bool = entry.id == desk.soundID
                Button {
                    desk.soundID = entry.id
                    desk.preview(sound: entry.id)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: entry.symbol)
                            .frame(width: 26)
                            .foregroundStyle(chosen ? Ink.glow : Ink.dim)
                        Text(entry.name)
                            .foregroundStyle(Ink.text)
                        Spacer(minLength: 0)
                        if chosen {
                            Image(systemName: "checkmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Ink.glow)
                        }
                    }
                }
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        } header: {
            Text(T("Sonnerie", "Sound"))
        }
    }

    @ViewBuilder
    private var effectSection: some View {
        Section {
            ChoiceGrid(items: Catalog.effects) { entry in
                ChoiceTile(title: entry.name, symbol: entry.symbol, selected: entry.id == desk.effectID,
                           locked: !shop.allows(entry.access)) {
                    guard shop.require(entry.access) else { return }
                    desk.effectID = entry.id
                    // On le voit tout de suite dans la pièce.
                    desk.previewEffect()
                }
            }
        } header: {
            Text(T("Effet de fin", "Finishing effect"))
        }
    }
}
