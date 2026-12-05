import SwiftUI
import UIKit

/// La page « Pièce vivante » : quatre interrupteurs (la fenêtre météo, la lumière du jour, le pense-bête, la musique),
/// l'état de la météo avec l'attribution qu'Apple demande, et de quoi déplacer chaque objet posé.
struct LivingPage: View {
    @Bindable var desk: LivingDesk
    let shop: Shop
    let arranger: Arranger

    /// La marque et le lien d'Apple Weather, une fois reçus.
    @State private var markURL: URL?
    @State private var legalURL: URL?

    /// La page des mentions d'Apple Weather, au cas où le service n'aurait pas donné la sienne.
    private static let usualLegalURL = URL(string: "https://weatherkit.apple.com/legal-attribution.html")

    var body: some View {
        let locked: Bool = !shop.allows(.pro)
        Form {
            Section {
                switchRow(T("Fenêtre météo", "Weather window"), symbol: "cloud.sun",
                          detail: T("Une fenêtre au mur, par laquelle on voit le ciel qu'il fait dehors : soleil, nuages, pluie, neige, orage.",
                                    "A window on the wall showing the sky outside: sun, clouds, rain, snow, storms."),
                          isOn: $desk.weather, locked: locked)
                if desk.weather {
                    weatherStatus
                    Toggle(T("Afficher la température", "Show the temperature"), isOn: $desk.showTemperature)
                    moveButton(T("Déplacer la fenêtre", "Move the window"), key: LivingDesk.windowKey, title: T("La fenêtre", "The window"))
                    attributionRow
                }
            } footer: {
                if desk.weather {
                    Text(T("Ta position, approximative, sert seulement à demander la météo du lieu à Apple Weather. Elle n'est ni gardée ni envoyée ailleurs.",
                           "Your approximate location is only used to ask Apple Weather for the local weather. It is not kept or sent anywhere else."))
                }
            }

            Section {
                switchRow(T("Lumière du jour", "Daylight"), symbol: "sun.horizon",
                          detail: T("La lumière de la pièce suit l'heure réelle : dorée à l'aube, pleine à midi, bleue la nuit.",
                                    "The room's light follows the real time: golden at dawn, full at noon, blue at night."),
                          isOn: $desk.daylight, locked: locked)
            }

            Section {
                switchRow(T("Prochain rendez-vous", "Next event"), symbol: "calendar",
                          detail: T("Un pense-bête collé au mur, avec le prochain rendez-vous de ton calendrier. Lu sur l'appareil, jamais envoyé.",
                                    "A sticky note on the wall with the next event from your calendar. Read on the device, never sent."),
                          isOn: $desk.calendar, locked: locked)
                if desk.calendar {
                    if desk.calendarDenied {
                        deniedRow(T("L'accès au calendrier est refusé.", "Calendar access is denied."))
                    }
                    moveButton(T("Déplacer le pense-bête", "Move the note"), key: LivingDesk.noteKey, title: T("Le pense-bête", "The note"))
                }
            }

            Section {
                switchRow(T("Musique en cours", "Now playing"), symbol: "music.note",
                          detail: T("Une affiche avec la pochette du morceau en cours dans l'app Musique, et une enceinte dont les membranes battent.",
                                    "A poster with the artwork of the song playing in the Music app, and a speaker whose cones pulse."),
                          isOn: $desk.music, locked: locked)
                if desk.music {
                    if desk.musicDenied {
                        deniedRow(T("L'accès à la musique est refusé.", "Music access is denied."))
                    }
                    moveButton(T("Déplacer l'affiche", "Move the poster"), key: LivingDesk.posterKey, title: T("L'affiche", "The poster"))
                    moveButton(T("Déplacer l'enceinte", "Move the speaker"), key: LivingDesk.speakerKey, title: T("L'enceinte", "The speaker"))
                }
            }
        }
        .scrollContentBackground(.hidden)
        .task(id: desk.weather) {
            guard desk.weather, markURL == nil else { return }
            if let found = await desk.attribution() {
                markURL = found.markURL
                legalURL = found.legalURL
            }
        }
    }

    // MARK: Les lignes

    /// Un interrupteur avec son symbole, un cadenas sans « Pro », et une phrase dessous.
    private func switchRow(_ title: String, symbol: String, detail: String, isOn: Binding<Bool>, locked: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: isOn) {
                HStack(spacing: 6) {
                    Image(systemName: symbol)
                    Text(title)
                    if locked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Ink.warn)
                            .accessibilityLabel(T("À débloquer avec Pro", "Unlock with Pro"))
                    }
                }
            }
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func moveButton(_ label: String, key: String, title: String) -> some View {
        Button {
            arranger.begin(key, title: title)
        } label: {
            Label(label, systemImage: "arrow.up.and.down.and.arrow.left.and.right")
        }
    }

    /// Une autorisation refusée : ce qui manque, et le chemin vers Réglages.
    private func deniedRow(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
                .font(.footnote)
                .foregroundStyle(Ink.warn)
            Button(T("Autoriser dans Réglages", "Allow in Settings")) { openSettings() }
                .buttonStyle(.borderless)
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    // MARK: La météo

    /// « 12°, pluie, mis à jour à 14:30 », ou pourquoi la météo manque.
    @ViewBuilder private var weatherStatus: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(weatherText)
                .font(.subheadline)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
            if desk.skyStatus == .locationDenied {
                if desk.sky != nil {
                    Text(T("La position est refusée : la météo ne se met plus à jour.", "Location is denied: the weather no longer updates."))
                        .font(.footnote)
                        .foregroundStyle(Ink.warn)
                }
                Button(T("Autoriser la position dans Réglages", "Allow location in Settings")) { openSettings() }
                    .buttonStyle(.borderless)
            } else if desk.skyStatus == .unavailable {
                if desk.sky != nil {
                    Text(T("Dernière mise à jour impossible.", "The last update failed."))
                        .font(.footnote)
                        .foregroundStyle(Ink.warn)
                }
                Button(T("Réessayer", "Try again")) { desk.retryWeather() }
                    .buttonStyle(.borderless)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var weatherText: String {
        if let sky = desk.sky {
            let degrees: String = desk.temperatureText ?? ""
            let time: String = sky.updated.formatted(date: .omitted, time: .shortened)
            let name: String = sky.condition.name
            return T("\(degrees), \(name), mis à jour à \(time)", "\(degrees), \(name), updated at \(time)")
        }
        switch desk.skyStatus {
        case .ok:
            return T("Recherche de la météo…", "Looking up the weather…")
        case .locationDenied:
            return T("Sans ta position, pas de météo : la fenêtre montre un ciel dégagé, d'après l'heure.",
                     "Without your location there is no weather: the window shows a clear sky for the time of day.")
        case .unavailable:
            return T("Météo indisponible pour le moment : la fenêtre montre un ciel dégagé, d'après l'heure.",
                     "The weather is unavailable right now: the window shows a clear sky for the time of day.")
        }
    }

    /// L'attribution exigée par Apple : la marque «  Weather » et le lien vers les sources des données.
    @ViewBuilder private var attributionRow: some View {
        HStack(spacing: 10) {
            if let markURL {
                AsyncImage(url: markURL) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Text("\u{F8FF} Weather").font(.footnote.weight(.semibold))
                }
                .frame(height: 14)
                .accessibilityLabel("Apple Weather")
            } else {
                Text("\u{F8FF} Weather")
                    .font(.footnote.weight(.semibold))
                    .accessibilityLabel("Apple Weather")
            }
            Spacer(minLength: 8)
            if let link = legalURL ?? LivingPage.usualLegalURL {
                Link(T("Sources des données", "Data sources"), destination: link)
                    .font(.footnote)
            }
        }
    }
}
