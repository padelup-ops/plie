import Foundation
import Observation
import SwiftUI
import UIKit

/// La pièce vivante, vue depuis l'interface : la fenêtre météo, la lumière qui suit l'heure, le pense-bête du prochain
/// rendez-vous, l'affiche et l'enceinte du morceau en cours.
///
/// Tout vit sur le fil principal. Chaque interrupteur est gardé d'un lancement à l'autre, éteint par défaut, et demande
/// « Pro ». Les autorisations (position, calendrier, musique) ne sont demandées qu'au moment où l'utilisateur allume
/// l'interrupteur correspondant ; rien n'est lu tant qu'il est éteint, ni quand l'app est à l'arrière-plan.
@Observable
final class LivingDesk {
    /// Les noms des objets dans la scène.
    static let windowKey = "window"
    static let noteKey = "note"
    static let posterKey = "poster"
    static let speakerKey = "speaker"

    private enum Keys {
        static let weather = "living.weather"
        static let daylight = "living.daylight"
        static let calendar = "living.calendar"
        static let music = "living.music"
        static let temperature = "living.temperature"
    }

    @ObservationIgnored private let stage: RoomStage
    @ObservationIgnored private let shop: Shop
    @ObservationIgnored private let store = UserDefaults.standard
    @ObservationIgnored private let skyService: SkyService
    @ObservationIgnored private let calendarService = CalendarService()
    @ObservationIgnored private let musicService = MusicService()
    @ObservationIgnored private let degrees: MeasurementFormatter = Sky.degreesFormatter()

    @ObservationIgnored private var window: WeatherWindow?
    @ObservationIgnored private var note: CalendarNote?
    @ObservationIgnored private var poster: NowPlayingPoster?
    @ObservationIgnored private var speaker: Speaker?

    /// L'app est au premier plan.
    @ObservationIgnored private var active = true
    /// Pendant une capture : rien n'est demandé, rien n'est lu, rien n'est enregistré.
    @ObservationIgnored private var forcing = false
    @ObservationIgnored private var forcedDate: Date?
    @ObservationIgnored private var forcedCondition: Sky.Condition?
    /// La minute pour laquelle la lumière du jour a été calculée.
    @ObservationIgnored private var minute: Int?
    /// Les battements reçus : de quoi ne relire le lecteur de musique qu'un battement sur dix.
    @ObservationIgnored private var seconds = 0
    @ObservationIgnored private var light = LightDirector.Daylight(level: 1, warmth: 0.5)
    @ObservationIgnored private var event: CalendarService.Next?
    @ObservationIgnored private var song: MusicService.Track?

    // MARK: Les interrupteurs

    /// La fenêtre météo.
    var weather: Bool {
        didSet {
            guard oldValue != weather else { return }
            if weather, !forcing, !shop.require(.pro) {
                weather = false
                return
            }
            if !forcing { store.set(weather, forKey: Keys.weather) }
            applyWeather(asking: true)
        }
    }

    /// La lumière de la pièce suit l'heure réelle.
    var daylight: Bool {
        didSet {
            guard oldValue != daylight else { return }
            if daylight, !forcing, !shop.require(.pro) {
                daylight = false
                return
            }
            if !forcing { store.set(daylight, forKey: Keys.daylight) }
            applyDaylight(moment(Date()))
        }
    }

    /// Le pense-bête du prochain rendez-vous.
    var calendar: Bool {
        didSet {
            guard oldValue != calendar else { return }
            if calendar, !forcing, !shop.require(.pro) {
                calendar = false
                return
            }
            if !forcing { store.set(calendar, forKey: Keys.calendar) }
            applyCalendar(asking: true)
        }
    }

    /// L'affiche et l'enceinte du morceau en cours.
    var music: Bool {
        didSet {
            guard oldValue != music else { return }
            if music, !forcing, !shop.require(.pro) {
                music = false
                return
            }
            if !forcing { store.set(music, forKey: Keys.music) }
            applyMusic(asking: true)
        }
    }

    /// L'étiquette de la température sur le rebord de la fenêtre.
    var showTemperature: Bool {
        didSet {
            guard oldValue != showTemperature else { return }
            store.set(showTemperature, forKey: Keys.temperature)
            guard let window else { return }
            let shown: Bool = showTemperature
            stage.change(window) { $0.showTemperature = shown }
        }
    }

    // MARK: L'état du moment

    /// Le dernier ciel connu.
    private(set) var sky: Sky?
    /// Pourquoi la météo manque, le cas échéant.
    private(set) var skyStatus: SkyService.Status = .ok
    /// L'accès au calendrier a été refusé : il faut passer par Réglages.
    private(set) var calendarDenied: Bool = false
    /// L'accès à la musique a été refusé.
    private(set) var musicDenied: Bool = false

    /// « 12° », dans l'unité de l'utilisateur.
    var temperatureText: String? {
        guard let sky else { return nil }
        return sky.temperatureText(degrees)
    }

    init(stage: RoomStage, shop: Shop) {
        self.stage = stage
        self.shop = shop
        let defaults = UserDefaults.standard
        let service = SkyService()
        skyService = service
        // Un interrupteur n'a pu passer à vrai qu'avec « Pro » : on ne revérifie pas ici (au lancement, la boutique n'a
        // pas encore relu les achats). En revanche, si l'autorisation n'a jamais été demandée sur cet appareil
        // (réglages restaurés d'une sauvegarde), l'interrupteur repart éteint : on ne demande rien au lancement.
        weather = defaults.bool(forKey: Keys.weather) && !service.needsPermission
        daylight = defaults.bool(forKey: Keys.daylight)
        calendar = defaults.bool(forKey: Keys.calendar) && !CalendarService.notAsked
        music = defaults.bool(forKey: Keys.music) && !MusicService.notAsked
        showTemperature = defaults.object(forKey: Keys.temperature) as? Bool ?? true

        service.onSky = { [weak self] new in self?.received(new) }
        calendarService.onChange = { [weak self] in self?.calendarChanged() }
        musicService.onChange = { [weak self] in self?.musicChanged() }

        applyDaylight(moment(Date()))
        if weather { applyWeather(asking: false) }
        if calendar { applyCalendar(asking: false) }
        if music { applyMusic(asking: false) }
    }

    // MARK: Le temps qui passe

    /// Appelé chaque seconde : recalcule la lumière du jour une fois par minute, relance la météo si elle date.
    func tick(_ now: Date) {
        seconds += 1
        let date: Date = moment(now)
        let stamp: Int = Int((date.timeIntervalSinceReferenceDate / 60).rounded(.down))
        if stamp != minute {
            minute = stamp
            applyDaylight(date)
        }
        guard active, !forcing else { return }
        if weather { skyService.refreshIfStale() }
        if music, seconds % 10 == 0 { musicService.read() }
    }

    /// L'app passe au premier plan ou à l'arrière-plan : à l'arrière-plan, plus rien n'est lu.
    func setActive(_ on: Bool) {
        guard on != active else { return }
        active = on
        guard !forcing else { return }
        if on {
            if weather { skyService.start(asking: false) }
            if calendar { calendarService.start(asking: false) }
            if music { musicService.start(asking: false) }
            applyDaylight(moment(Date()))
        } else {
            skyService.stop()
            calendarService.stop()
            musicService.stop()
        }
    }

    /// L'utilisateur redemande la météo (après « indisponible »).
    func retryWeather() {
        guard weather, active, !forcing else { return }
        skyService.start(asking: true)
        skyService.retry()
    }

    /// La marque et le lien qu'Apple demande d'afficher à côté de la météo.
    func attribution() async -> (markURL: URL, legalURL: URL)? {
        await skyService.attribution()
    }

    /// L'heure qui compte : celle d'une capture si elle est imposée, sinon la vraie.
    private func moment(_ now: Date) -> Date {
        forcedDate ?? ClockSource.frozen ?? now
    }

    // MARK: La lumière du jour

    private func applyDaylight(_ date: Date) {
        let new: LightDirector.Daylight = Daytime.light(at: date, sunrise: sky?.sunrise, sunset: sky?.sunset)
        // La lumière de la pièce ne suit l'heure que si l'interrupteur est allumé ; le ciel de la fenêtre, toujours.
        let wanted: LightDirector.Daylight? = daylight ? new : nil
        if stage.light.daylight != wanted { stage.light.daylight = wanted }
        guard new != light else { return }
        light = new
        guard let window else { return }
        stage.change(window) {
            $0.daylight = new.level
            $0.warmth = new.warmth
        }
    }

    // MARK: La météo

    private func applyWeather(asking: Bool) {
        guard weather else {
            if window != nil {
                window = nil
                stage.set(nil, key: LivingDesk.windowKey)
            }
            skyService.stop()
            return
        }
        if window == nil {
            // Tant qu'elle n'est pas confiée à la scène, on la règle directement.
            let new = WeatherWindow()
            new.sky = sky
            new.daylight = light.level
            new.warmth = light.warmth
            new.showTemperature = showTemperature
            #if DEBUG
            new.forcedCondition = forcedCondition
            #endif
            window = new
            stage.set(new, key: LivingDesk.windowKey)
        }
        if active, !forcing { skyService.start(asking: asking) }
    }

    private func received(_ new: Sky?) {
        guard !forcing else { return }
        let status: SkyService.Status = skyService.status
        if status != skyStatus { skyStatus = status }
        guard new != sky else { return }
        sky = new
        pushSky()
        // Le lever et le coucher du soleil viennent d'arriver, ou de changer.
        applyDaylight(moment(Date()))
    }

    private func pushSky() {
        guard let window else { return }
        let value: Sky? = sky
        stage.change(window) { $0.sky = value }
    }

    // MARK: Le calendrier

    private func applyCalendar(asking: Bool) {
        guard calendar else {
            if note != nil {
                note = nil
                stage.set(nil, key: LivingDesk.noteKey)
            }
            calendarService.stop()
            return
        }
        if note == nil {
            let new = CalendarNote()
            if let event {
                new.event = (title: event.title, start: event.start)
                new.allDay = event.allDay
            }
            note = new
            stage.set(new, key: LivingDesk.noteKey)
        }
        if active, !forcing { calendarService.start(asking: asking) }
    }

    private func calendarChanged() {
        guard !forcing else { return }
        let denied: Bool = calendarService.permission == .denied
        if denied != calendarDenied { calendarDenied = denied }
        event = calendarService.next
        pushEvent()
    }

    private func pushEvent() {
        guard let note else { return }
        let value: CalendarService.Next? = event
        stage.change(note) {
            if let value {
                $0.event = (title: value.title, start: value.start)
                $0.allDay = value.allDay
            } else {
                $0.event = nil
                $0.allDay = false
            }
        }
    }

    // MARK: La musique

    private func applyMusic(asking: Bool) {
        guard music else {
            if poster != nil {
                poster = nil
                stage.set(nil, key: LivingDesk.posterKey)
            }
            if speaker != nil {
                speaker = nil
                stage.set(nil, key: LivingDesk.speakerKey)
            }
            musicService.stop()
            return
        }
        if poster == nil {
            let new = NowPlayingPoster()
            if let song { new.track = (title: song.title, artist: song.artist, artwork: song.artwork) }
            poster = new
            stage.set(new, key: LivingDesk.posterKey)
        }
        if speaker == nil {
            let new = Speaker()
            new.playing = song?.isPlaying ?? false
            speaker = new
            stage.set(new, key: LivingDesk.speakerKey)
        }
        if active, !forcing { musicService.start(asking: asking) }
    }

    private func musicChanged() {
        guard !forcing else { return }
        let denied: Bool = musicService.permission == .denied
        if denied != musicDenied { musicDenied = denied }
        song = musicService.track
        pushSong()
    }

    private func pushSong() {
        let value: MusicService.Track? = song
        if let poster {
            stage.change(poster) {
                if let value {
                    $0.track = (title: value.title, artist: value.artist, artwork: value.artwork)
                } else {
                    $0.track = nil
                }
            }
        }
        if let speaker {
            let playing: Bool = value?.isPlaying ?? false
            stage.change(speaker) { $0.playing = playing }
        }
    }

    // MARK: Les captures

    #if DEBUG
    /// Pour les captures : impose un ciel, une heure, un faux rendez-vous, un faux morceau, sans autorisation, sans
    /// réseau, sans « Pro » et sans rien enregistrer. Ce qui n'est pas précisé reste comme il est. Une fois appelée,
    /// plus aucun service ne tourne jusqu'au prochain lancement.
    func force(condition: Sky.Condition? = nil, temperature: Double = 12, time: Date? = nil,
               event: (title: String, start: Date)? = nil, track: (title: String, artist: String)? = nil) {
        forcing = true
        skyService.stop()
        calendarService.stop()
        musicService.stop()
        if let time { forcedDate = time }
        let now: Date = moment(Date())
        if let condition {
            forcedCondition = condition
            let covered: Double = condition == .clear ? 0.05 : 0.8
            let fake = Sky(condition: condition, temperature: temperature, isDaylight: true, sunrise: nil, sunset: nil,
                           cloudCover: covered, updated: now)
            sky = fake
            skyStatus = .ok
            weather = true
            if let window {
                stage.change(window) {
                    $0.sky = fake
                    $0.forcedCondition = condition
                }
            }
        }
        // Une heure imposée : la lumière de la pièce la suit.
        if time != nil { daylight = true }
        if let event {
            self.event = CalendarService.Next(title: event.title, start: event.start, allDay: false)
            calendar = true
            pushEvent()
        }
        if let track {
            song = MusicService.Track(title: track.title, artist: track.artist, artwork: nil, isPlaying: true)
            music = true
            pushSong()
        }
        applyDaylight(now)
    }

    /// Les arguments de lancement de la pièce vivante : `-sky rain` (clear, partlyCloudy, cloudy, fog, rain, storm,
    /// snow), `-skyTemp 12`, `-event "14:30|Dentiste"` (sans heure : dans une heure et demie), `-track "Titre|Artiste"`,
    /// `-daylight YES` (la lumière de la pièce suit l'heure, celle de `-time` si elle est donnée).
    func readLaunchArguments() {
        let defaults = UserDefaults.standard
        let now: Date = moment(Date())
        var condition: Sky.Condition?
        if let name = defaults.string(forKey: "sky") { condition = Sky.Condition(rawValue: name) }
        var temperature: Double = 12
        if let text = defaults.string(forKey: "skyTemp"), let value = Double(text) { temperature = value }

        var event: (title: String, start: Date)?
        if let text = defaults.string(forKey: "event"), !text.isEmpty {
            let parts: [String] = text.split(separator: "|", maxSplits: 1).map { String($0) }
            var start: Date = now.addingTimeInterval(90 * 60)
            var title: String = text
            if parts.count == 2 {
                title = parts[1]
                let clock: [Int] = parts[0].split(separator: ":").compactMap { Int($0) }
                if clock.count == 2, let at = Calendar.current.date(bySettingHour: clock[0], minute: clock[1], second: 0, of: now) {
                    start = at
                }
            }
            event = (title: title, start: start)
        }

        var track: (title: String, artist: String)?
        if let text = defaults.string(forKey: "track"), !text.isEmpty {
            let parts: [String] = text.split(separator: "|", maxSplits: 1).map { String($0) }
            if let first = parts.first {
                track = (title: first, artist: parts.count > 1 ? parts[1] : "")
            }
        }

        let lit: Bool = defaults.bool(forKey: "daylight")
        guard condition != nil || event != nil || track != nil || lit else { return }
        force(condition: condition, temperature: temperature, time: lit ? now : nil, event: event, track: track)
    }
    #endif
}
