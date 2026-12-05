import CoreLocation
import Foundation
import WeatherKit

/// Le ciel du moment, tel que la fenêtre de la pièce le montre.
struct Sky: Equatable {
    /// Toutes les météos d'Apple, rangées en sept ciels qu'on sait dessiner.
    enum Condition: String, CaseIterable {
        case clear, partlyCloudy, cloudy, fog, rain, storm, snow

        /// Le nom du ciel, en minuscules, pour une phrase : « 12°, pluie ».
        var name: String {
            switch self {
            case .clear: return T("ciel dégagé", "clear sky")
            case .partlyCloudy: return T("éclaircies", "partly cloudy")
            case .cloudy: return T("nuageux", "cloudy")
            case .fog: return T("brouillard", "fog")
            case .rain: return T("pluie", "rain")
            case .storm: return T("orage", "thunderstorm")
            case .snow: return T("neige", "snow")
            }
        }
    }

    var condition: Condition
    /// En degrés Celsius.
    var temperature: Double
    var isDaylight: Bool
    var sunrise: Date?
    var sunset: Date?
    /// De 0 (ciel nu) à 1 (couvert).
    var cloudCover: Double
    var updated: Date

    /// De quoi écrire la température dans l'unité de l'utilisateur. Un par fil : ne pas le partager.
    static func degreesFormatter() -> MeasurementFormatter {
        let formatter = MeasurementFormatter()
        formatter.unitOptions = .temperatureWithoutUnit
        formatter.numberFormatter.maximumFractionDigits = 0
        return formatter
    }

    /// « 12° » (ou « 54° » là où l'on compte en Fahrenheit).
    func temperatureText(_ formatter: MeasurementFormatter) -> String {
        // Pas de « -0° ».
        let celsius: Double = abs(temperature) < 0.5 ? 0 : temperature
        return formatter.string(from: Measurement(value: celsius, unit: UnitTemperature.celsius))
    }
}

/// La météo du lieu, par WeatherKit. Tout se passe sur le fil principal.
///
/// La position n'est demandée qu'« approximative » et une seule fois par mise à jour ; elle ne sert qu'à interroger le
/// service météo d'Apple. Une mise à jour toutes les trente minutes, pas plus. Quoi qu'il arrive (pas de capacité
/// WeatherKit, pas de réseau, simulateur, position refusée), on garde le dernier ciel connu ou `nil` : rien ne plante
/// et rien ne tourne en boucle.
final class SkyService: NSObject, CLLocationManagerDelegate {
    enum Status: Equatable {
        /// Tout va bien (ou la première réponse n'est pas encore arrivée : `sky` vaut alors `nil`).
        case ok
        /// L'utilisateur a refusé la position : il faut passer par Réglages.
        case locationDenied
        /// Pas de réponse : pas de réseau, pas de position, service indisponible.
        case unavailable
    }

    /// Le temps entre deux mises à jour.
    static let period: TimeInterval = 30 * 60
    /// Après un échec, on réessaie un peu plus tôt, mais pas tout de suite.
    private static let retryDelay: TimeInterval = 5 * 60

    /// Appelé quand le ciel ou l'état change.
    var onSky: ((Sky?) -> Void)?
    private(set) var sky: Sky?
    private(set) var status: Status = .ok

    private lazy var manager: CLLocationManager = {
        let manager = CLLocationManager()
        manager.delegate = self
        // Un quartier suffit pour la météo : on ne demande pas mieux.
        manager.desiredAccuracy = kCLLocationAccuracyReduced
        return manager
    }()
    private var timer: Timer?
    private var running = false
    /// On attend la réponse de l'utilisateur à la demande d'autorisation.
    private var waiting = false
    /// On attend la position.
    private var locating = false
    /// Une mise à jour est en cours depuis ce moment-là.
    private var busySince: Date?
    /// La dernière tentative, réussie ou non.
    private var attempted: Date?
    private var lastLocation: CLLocation?
    private var task: Task<Void, Never>?

    /// L'autorisation de position n'a encore jamais été demandée.
    var needsPermission: Bool { manager.authorizationStatus == .notDetermined }

    private var authorized: Bool {
        let authorization: CLAuthorizationStatus = manager.authorizationStatus
        return authorization == .authorizedWhenInUse || authorization == .authorizedAlways
    }

    // MARK: Marche, arrêt

    /// Met la météo en marche. `asking` : on peut demander l'autorisation de position (l'utilisateur vient d'allumer
    /// l'interrupteur) ; sinon on se contente de ce qui est déjà accordé.
    func start(asking: Bool = true) {
        if !running {
            running = true
            let tick = Timer(timeInterval: 5 * 60, repeats: true) { [weak self] _ in self?.refreshIfStale() }
            tick.tolerance = 30
            RunLoop.main.add(tick, forMode: .common)
            timer = tick
        }
        if status == .locationDenied, authorized {
            // L'utilisateur est passé par Réglages pendant qu'on ne regardait pas.
            attempted = nil
            report(.ok)
        }
        if asking, needsPermission {
            refresh(asking: true)
        } else {
            refreshIfStale()
        }
    }

    func stop() {
        guard running else { return }
        running = false
        timer?.invalidate()
        timer = nil
        task?.cancel()
        task = nil
        if locating { manager.stopUpdatingLocation() }
        // Une mise à jour interrompue ne compte pas : on la refera au retour.
        if busySince != nil || waiting { attempted = nil }
        locating = false
        waiting = false
        busySince = nil
    }

    /// Relance la météo si la dernière a plus de trente minutes (ou si le dernier essai a échoué il y a cinq minutes).
    /// On peut l'appeler chaque seconde : la plupart du temps elle ne fait rien.
    func refreshIfStale() {
        guard running, !waiting, status != .locationDenied else { return }
        if let last = attempted {
            let fresh: Bool = status == .ok && sky != nil
            let wait: TimeInterval = fresh ? SkyService.period : SkyService.retryDelay
            if Date().timeIntervalSince(last) < wait { return }
        }
        refresh(asking: false)
    }

    /// L'utilisateur demande un nouvel essai, tout de suite.
    func retry() {
        guard running else { return }
        refresh(asking: true)
    }

    private func refresh(asking: Bool) {
        guard running else { return }
        // Une mise à jour est déjà en route (au pire, on l'abandonne au bout d'une minute).
        if let since = busySince, Date().timeIntervalSince(since) < 60 { return }
        let authorization: CLAuthorizationStatus = manager.authorizationStatus
        switch authorization {
        case .notDetermined:
            if asking {
                // La question est peut-être déjà à l'écran : on ne la repose pas.
                if !waiting {
                    waiting = true
                    manager.requestWhenInUseAuthorization()
                }
            } else {
                attempted = Date()
                report(.unavailable)
            }
        case .denied, .restricted:
            report(.locationDenied)
        case .authorizedWhenInUse, .authorizedAlways:
            attempted = Date()
            busySince = Date()
            locating = true
            manager.requestLocation()
        @unknown default:
            attempted = Date()
            report(.unavailable)
        }
    }

    // MARK: La position

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard running else { return }
        let authorization: CLAuthorizationStatus = manager.authorizationStatus
        switch authorization {
        case .authorizedWhenInUse, .authorizedAlways:
            // On n'y va que si l'on attendait cette réponse : ce rappel arrive aussi tout seul à la création.
            let blocked: Bool = waiting || status == .locationDenied
            waiting = false
            if blocked {
                report(.ok)
                refresh(asking: false)
            }
        case .denied, .restricted:
            waiting = false
            report(.locationDenied)
        case .notDetermined:
            break
        @unknown default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        lastLocation = location
        guard running, locating else { return }
        locating = false
        fetch(location)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard running, locating else { return }
        locating = false
        // Pas de position cette fois : la dernière connue fait l'affaire, la météo ne change pas d'une rue à l'autre.
        if let known = lastLocation ?? manager.location {
            fetch(known)
        } else {
            busySince = nil
            report(.unavailable)
        }
    }

    // MARK: La météo

    private func fetch(_ location: CLLocation) {
        // Au centième de degré (un kilomètre environ) : le service n'a pas besoin d'en savoir plus.
        let latitude: Double = (location.coordinate.latitude * 100).rounded() / 100
        let longitude: Double = (location.coordinate.longitude * 100).rounded() / 100
        let place = CLLocation(latitude: latitude, longitude: longitude)
        task?.cancel()
        task = Task { @MainActor [weak self] in
            do {
                let weather = try await WeatherService.shared.weather(for: place)
                let current = weather.currentWeather
                let today = weather.dailyForecast.first
                let celsius: Double = current.temperature.converted(to: .celsius).value
                let new = Sky(condition: SkyService.condition(current.condition), temperature: celsius,
                              isDaylight: current.isDaylight, sunrise: today?.sun.sunrise, sunset: today?.sun.sunset,
                              cloudCover: current.cloudCover, updated: Date())
                if Task.isCancelled { return }
                self?.accept(new)
            } catch {
                if Task.isCancelled { return }
                self?.fail()
            }
        }
    }

    private func accept(_ new: Sky) {
        guard running else { return }
        busySince = nil
        sky = new
        status = .ok
        onSky?(sky)
    }

    private func fail() {
        guard running else { return }
        busySince = nil
        report(.unavailable)
    }

    private func report(_ new: Status) {
        guard new != status else { return }
        status = new
        onSky?(sky)
    }

    /// Range les météos de WeatherKit dans nos sept ciels.
    static func condition(_ condition: WeatherCondition) -> Sky.Condition {
        switch condition {
        case .clear, .mostlyClear, .hot, .frigid:
            return .clear
        case .partlyCloudy, .breezy, .windy, .sunShowers, .sunFlurries:
            return .partlyCloudy
        case .cloudy, .mostlyCloudy:
            return .cloudy
        case .foggy, .haze, .smoky, .blowingDust:
            return .fog
        case .drizzle, .rain, .heavyRain, .freezingDrizzle, .freezingRain, .hail:
            return .rain
        case .thunderstorms, .isolatedThunderstorms, .scatteredThunderstorms, .strongStorms, .hurricane, .tropicalStorm:
            return .storm
        case .snow, .heavySnow, .flurries, .blizzard, .blowingSnow, .sleet, .wintryMix:
            return .snow
        default:
            return .cloudy
        }
    }

    // MARK: L'attribution

    /// Ce qu'Apple demande d'afficher à côté de la météo : sa marque et le lien vers les sources des données.
    /// `nil` si le service ne répond pas.
    func attribution() async -> (markURL: URL, legalURL: URL)? {
        do {
            let attribution = try await WeatherService.shared.attribution
            return (markURL: attribution.combinedMarkDarkURL, legalURL: attribution.legalPageURL)
        } catch {
            return nil
        }
    }
}

/// La lumière du jour d'après l'heure : la nuit, l'aube, le plein jour, le crépuscule.
enum Daytime {
    /// Sans lever ni coucher connus : 7 h 00 et 19 h 30.
    private static let usualSunrise: Double = 7 * 3600
    private static let usualSunset: Double = 19.5 * 3600
    /// L'aube commence 40 minutes avant le lever et le plein jour arrive 40 minutes après ; pareil au coucher.
    private static let twilight: Double = 40 * 60

    /// Le niveau de jour, de 0 (nuit) à 1 (plein jour), et la chaleur de la lumière : dorée à l'aube et au crépuscule,
    /// neutre à midi, froide la nuit.
    static func light(at date: Date, sunrise: Date?, sunset: Date?) -> LightDirector.Daylight {
        let now: Double = seconds(date)
        var dawn: Double = usualSunrise
        var dusk: Double = usualSunset
        if let sunrise { dawn = seconds(sunrise) }
        if let sunset { dusk = seconds(sunset) }
        // Un lever après le coucher (fuseau d'ailleurs, jour polaire) : on revient aux heures habituelles.
        if dusk - dawn < 2 * twilight {
            dawn = usualSunrise
            dusk = usualSunset
        }
        let up: Double = smooth((now - (dawn - twilight)) / (2 * twilight))
        let down: Double = 1 - smooth((now - (dusk - twilight)) / (2 * twilight))
        let level: Double = min(up, down)

        // L'heure dorée : au plus fort au lever et au coucher, éteinte une heure avant et une heure après.
        let nearDawn: Double = max(0, 1 - abs(now - dawn) / 3600)
        let nearDusk: Double = max(0, 1 - abs(now - dusk) / 3600)
        let golden: Double = max(nearDawn, nearDusk)
        let base: Double = 0.12 + (0.5 - 0.12) * level
        let warmth: Double = base + (0.95 - base) * golden
        return LightDirector.Daylight(level: Float(level), warmth: Float(warmth))
    }

    /// Les secondes écoulées depuis minuit, à l'heure de l'appareil.
    private static func seconds(_ date: Date) -> Double {
        let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        let hours: Double = Double(parts.hour ?? 0) * 3600
        let minutes: Double = Double(parts.minute ?? 0) * 60
        return hours + minutes + Double(parts.second ?? 0)
    }

    private static func smooth(_ x: Double) -> Double {
        let t: Double = max(0, min(1, x))
        return t * t * (3 - 2 * t)
    }
}
