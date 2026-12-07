import SwiftUI
import CoreGraphics

// MARK: - Textes

/// Tout texte montré à l'utilisateur passe par `L("English text")`.
/// La clé est le texte anglais ; les autres langues sont dans les fichiers `xx.lproj/Localizable.strings`,
/// fabriqués par `tools/strings.py`.
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/// Texte avec des valeurs : `L("%d pages", count)`.
func L(_ key: String, _ args: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), locale: Locale.current, arguments: args)
}

// MARK: - Modes de prise de vue

enum CaptureMode: String, CaseIterable, Identifiable {
    case photo, video, document

    var id: String { rawValue }

    var title: String {
        switch self {
        case .photo: return L("Photo")
        case .video: return L("Video")
        case .document: return L("Document")
        }
    }

    var symbol: String {
        switch self {
        case .photo: return "camera"
        case .video: return "video"
        case .document: return "doc.viewfinder"
        }
    }
}

/// La position de l'appareil : téléphone classique (ou iPhone Duo fermé), Duo grand ouvert, Duo à moitié plié posé sur une table.
enum Posture: Equatable {
    case regular, open, tabletop

    /// `degrees` : l'angle de la charnière (180 = à plat), nil si l'appareil n'a pas de charnière.
    static func from(hingeDegrees degrees: Double?) -> Posture {
        guard let degrees else { return .regular }
        if degrees < 40 { return .regular }
        if degrees < 150 { return .tabletop }
        return .open
    }
}

enum VideoResolution: String, CaseIterable, Identifiable {
    case hd, uhd

    var id: String { rawValue }
    var title: String { self == .hd ? "1080p" : "4K" }
    var width: Int32 { self == .hd ? 1920 : 3840 }
    var height: Int32 { self == .hd ? 1080 : 2160 }
}

enum PhotoFormat: String, CaseIterable, Identifiable {
    case heif, jpeg

    var id: String { rawValue }
    var title: String { self == .heif ? "HEIF" : "JPEG" }
}

// MARK: - Le contour d'une feuille

/// Les quatre coins d'une feuille dans l'image, en coordonnées de 0 à 1, origine en haut à gauche,
/// l'image étant vue à l'endroit (comme à l'écran).
struct DocumentQuad: Equatable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint

    var corners: [CGPoint] { [topLeft, topRight, bottomRight, bottomLeft] }

    /// La part de l'image couverte par la feuille (0 à 1).
    var area: CGFloat {
        let p = corners
        var sum: CGFloat = 0
        for i in 0..<4 {
            let a = p[i], b = p[(i + 1) % 4]
            sum += a.x * b.y - b.x * a.y
        }
        return abs(sum) / 2
    }

    /// Le plus grand déplacement d'un coin entre deux contours.
    func distance(to other: DocumentQuad) -> CGFloat {
        zip(corners, other.corners).map { hypot($0.x - $1.x, $0.y - $1.y) }.max() ?? 0
    }
}

// MARK: - Réglages

/// Les réglages de l'app, gardés dans UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let store = UserDefaults.standard

    @Published var showGrid: Bool { didSet { store.set(showGrid, forKey: "showGrid") } }
    @Published var showLevel: Bool { didSet { store.set(showLevel, forKey: "showLevel") } }
    /// Retardateur en secondes : 0 (aucun), 3 ou 10.
    @Published var timerSeconds: Int { didSet { store.set(timerSeconds, forKey: "timerSeconds") } }
    /// Enregistrer le lieu dans les photos (demande l'autorisation de localisation).
    @Published var saveLocation: Bool { didSet { store.set(saveLocation, forKey: "saveLocation") } }
    /// Petite vibration au moment de la prise de vue.
    @Published var captureHaptic: Bool { didSet { store.set(captureHaptic, forKey: "captureHaptic") } }
    /// Bref clignotement de l'écran au moment de la prise de vue.
    @Published var captureBlink: Bool { didSet { store.set(captureBlink, forKey: "captureBlink") } }
    /// En mode Document : déclencher tout seul quand la feuille ne bouge plus.
    @Published var autoDocument: Bool { didSet { store.set(autoDocument, forKey: "autoDocument") } }
    @Published var videoResolution: VideoResolution { didSet { store.set(videoResolution.rawValue, forKey: "videoResolution") } }
    /// 30 ou 60 images par seconde.
    @Published var videoFPS: Int { didSet { store.set(videoFPS, forKey: "videoFPS") } }
    @Published var videoHDR: Bool { didSet { store.set(videoHDR, forKey: "videoHDR") } }
    @Published var photoFormat: PhotoFormat { didSet { store.set(photoFormat.rawValue, forKey: "photoFormat") } }
    /// Garder les selfies en miroir, comme dans l'aperçu.
    @Published var mirrorSelfies: Bool { didSet { store.set(mirrorSelfies, forKey: "mirrorSelfies") } }
    /// Lire les codes QR quand la caméra en voit un.
    @Published var scanCodes: Bool { didSet { store.set(scanCodes, forKey: "scanCodes") } }
    /// iPhone Duo ouvert : montrer l'aperçu sur l'écran extérieur, à la personne photographiée.
    @Published var outerPreview: Bool { didSet { store.set(outerPreview, forKey: "outerPreview") } }
    @Published var hasSeenWelcome: Bool { didSet { store.set(hasSeenWelcome, forKey: "hasSeenWelcome") } }

    private init() {
        store.register(defaults: [
            "showGrid": false, "showLevel": false, "timerSeconds": 0, "saveLocation": false,
            "captureHaptic": true, "captureBlink": true, "autoDocument": true,
            "videoResolution": VideoResolution.uhd.rawValue, "videoFPS": 30, "videoHDR": false,
            "photoFormat": PhotoFormat.heif.rawValue, "mirrorSelfies": true, "scanCodes": true,
            "outerPreview": true, "hasSeenWelcome": false,
        ])
        showGrid = store.bool(forKey: "showGrid")
        showLevel = store.bool(forKey: "showLevel")
        timerSeconds = store.integer(forKey: "timerSeconds")
        saveLocation = store.bool(forKey: "saveLocation")
        captureHaptic = store.bool(forKey: "captureHaptic")
        captureBlink = store.bool(forKey: "captureBlink")
        autoDocument = store.bool(forKey: "autoDocument")
        videoResolution = VideoResolution(rawValue: store.string(forKey: "videoResolution") ?? "") ?? .uhd
        videoFPS = store.integer(forKey: "videoFPS") == 60 ? 60 : 30
        videoHDR = store.bool(forKey: "videoHDR")
        photoFormat = PhotoFormat(rawValue: store.string(forKey: "photoFormat") ?? "") ?? .heif
        mirrorSelfies = store.bool(forKey: "mirrorSelfies")
        scanCodes = store.bool(forKey: "scanCodes")
        outerPreview = store.bool(forKey: "outerPreview")
        hasSeenWelcome = store.bool(forKey: "hasSeenWelcome")
    }
}
