import ARKit
import AVFoundation
import CoreMotion
import Metal
import UIKit
import simd

// MARK: - Ce que cet appareil sait faire
//
// Rien n'est supposé d'après le nom du modèle : chaque capacité est demandée au système au moment de s'en servir.

struct DeviceCapabilities {
    var machine = ""
    var system = ""
    /// Le suivi du visage en 3D d'ARKit (capteur de profondeur).
    var faceTracking = false
    var frontCamera = false
    var cameraAccess = AVAuthorizationStatus.notDetermined
    var motion = false
    var metal = false
    var gpu = ""
    var maximumFramesPerSecond = 60
    var nativePixels = SIMD2<Float>(0, 0)
    var nativeScale: Float = 1
    var pixelsPerInch: Float = 0
    var densityVerified = false
    /// L'angle de la charnière est-il lisible sur cet appareil ?
    var hingeAPI = false
    /// L'écran en service et la façon dont l'appareil est tenu (appareil pliable), ou rien.
    var display: String?
    /// La caméra retenue pour suivre le visage, et sur quoi repose ce choix.
    var camera: String?
    /// Appareil pliable : de quel côté du pli est l'objectif, et d'où on le tient.
    var lens: String?
    var thermal = ProcessInfo.ThermalState.nominal
    var lowPower = false
    /// Un écran d'iPhone ou d'iPad n'a ni barrière de parallaxe ni réseau de lentilles : il ne peut pas envoyer
    /// une image différente à chaque œil. Aucune API ne dit le contraire, cette valeur est donc toujours fausse.
    let glassesFreeStereo = false
}

struct CapabilityLine: Identifiable {
    let id: Int
    var title: String
    var value: String
    var available: Bool
    var note: String?
}

enum DeviceCapabilityManager {
    static func probe(screen: UIScreen) -> DeviceCapabilities {
        probe(reading: DisplayReading(screen: screen, pad: UIDevice.current.userInterfaceIdiom == .pad))
    }

    /// `reading` : ce que le système dit de l'écran qui montre la fenêtre de l'app.
    static func probe(reading: DisplayReading) -> DeviceCapabilities {
        var c = DeviceCapabilities()
        c.machine = ScreenCalibrationEngine.machine
        c.system = UIDevice.current.systemVersion
        c.faceTracking = ARFaceTrackingConfiguration.isSupported
        c.frontCamera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) != nil
        c.cameraAccess = AVCaptureDevice.authorizationStatus(for: .video)
        c.motion = CMMotionManager().isDeviceMotionAvailable
        if let device = MTLCreateSystemDefaultDevice() {
            c.metal = true
            c.gpu = device.name
        }
        c.maximumFramesPerSecond = reading.maximumFramesPerSecond
        c.nativePixels = reading.nativePixels
        c.nativeScale = reading.nativeScale
        let density = ScreenCalibrationEngine.density(machine: c.machine, scale: c.nativeScale, pad: reading.pad)
        c.pixelsPerInch = density.pixelsPerInch
        c.densityVerified = density.verified
        #if DUO_SDK
        if #available(iOS 27.1, *) { c.hingeAPI = true }
        #endif
        c.thermal = ProcessInfo.processInfo.thermalState
        c.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        return c
    }

    /// La cadence la plus haute d'un écran, telle que le système l'annonce, rendue utilisable. Un écran qui s'allume
    /// à peine peut annoncer un instant une valeur très basse (relevé sur le simulateur de l'iPhone Duo : 1 image
    /// par seconde juste après la fermeture) : en dessous de 30, la valeur n'est pas retenue, et 60 la remplace
    /// jusqu'à la lecture suivante.
    static func screenRate(told: Int) -> Int {
        told >= 30 ? told : 60
    }

    /// Combien d'images par seconde demander. Un appareil qui chauffe ou qui économise sa batterie redescend à 60 ;
    /// en veille (personne devant l'écran), une image par seconde suffit.
    static func frameRate(maximum: Int, thermal: ProcessInfo.ThermalState, lowPower: Bool, asleep: Bool) -> Int {
        if asleep { return 1 }
        switch thermal {
        case .critical: return 30
        case .serious: return min(60, maximum)
        default: return lowPower ? min(60, maximum) : maximum
        }
    }

    /// La part de la résolution que le rendu en deux images garde quand l'appareil chauffe.
    static func renderScale(thermal: ProcessInfo.ThermalState) -> Float {
        switch thermal {
        case .critical: return 0.6
        case .serious: return 0.75
        default: return 1
        }
    }

    static func thermalName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return T("normale", "nominal")
        case .fair: return T("tiède", "fair")
        case .serious: return T("chaude", "serious")
        case .critical: return T("critique", "critical")
        @unknown default: return "?"
        }
    }

    /// Le rapport de compatibilité, ligne par ligne, tel qu'il s'affiche dans le panneau 3D.
    static func report(_ c: DeviceCapabilities) -> [CapabilityLine] {
        let yes = T("oui", "yes"), no = T("non", "no")
        let access: String
        switch c.cameraAccess {
        case .authorized: access = T("accordé", "granted")
        case .notDetermined: access = T("pas encore demandé", "not asked yet")
        default: access = T("refusé", "denied")
        }
        return [
            CapabilityLine(id: 0, title: T("Modèle", "Model"), value: "\(c.machine) · iOS \(c.system)", available: true),
            CapabilityLine(id: 1, title: T("Suivi du visage en 3D (ARKit)", "3D face tracking (ARKit)"), value: c.faceTracking ? yes : no,
                           available: c.faceTracking,
                           note: c.faceTracking ? nil : T("Les yeux sont repérés dans l'image de la caméra avant, et leur distance est estimée.",
                                                          "The eyes are found in the front camera image, and their distance is estimated.")),
            CapabilityLine(id: 2, title: T("Caméra avant", "Front camera"), value: c.frontCamera ? access : no,
                           available: c.frontCamera && c.cameraAccess == .authorized,
                           note: c.cameraAccess == .denied || c.cameraAccess == .restricted
                               ? T("Sans caméra, c'est l'inclinaison de l'appareil qui déplace le point de vue.",
                                   "Without the camera, tilting the device moves the viewpoint.") : nil),
            CapabilityLine(id: 3, title: T("Capteur de mouvement", "Motion sensor"), value: c.motion ? yes : no, available: c.motion),
            CapabilityLine(id: 4, title: "Metal", value: c.metal ? c.gpu : no, available: c.metal,
                           note: c.metal ? nil : T("Sans Metal, seul le mode Perspective dynamique est proposé.",
                                                   "Without Metal, only the Dynamic perspective mode is offered.")),
            CapabilityLine(id: 5, title: T("Écran", "Display"),
                           value: "\(Int(c.nativePixels.x)) × \(Int(c.nativePixels.y)) px · \(Int(c.pixelsPerInch)) ppp · \(c.maximumFramesPerSecond) Hz",
                           available: true,
                           note: c.densityVerified ? nil : T("Densité de la famille d'appareils : vérifiez la taille réelle avec la barre de 5 cm.",
                                                             "Density of the device family: check the true size with the 5 cm bar.")),
            CapabilityLine(id: 6, title: T("Angle de la charnière", "Hinge angle"), value: c.hingeAPI ? yes : no, available: c.hingeAPI),
            CapabilityLine(id: 7, title: T("Relief sans lunettes", "Glasses-free stereo"), value: no, available: false,
                           note: T("L'écran n'a ni barrière de parallaxe ni lentilles : il montre la même image aux deux yeux. Le vrai relief passe par des lunettes rouge-cyan, une visionneuse ou un film lenticulaire.",
                                   "The screen has no parallax barrier and no lenses: it shows the same picture to both eyes. True stereo needs red-cyan glasses, a viewer or a lenticular film.")),
            CapabilityLine(id: 8, title: T("Température", "Thermal state"), value: thermalName(c.thermal) + (c.lowPower ? " · " + T("économie d'énergie", "low power") : ""),
                           available: c.thermal == .nominal || c.thermal == .fair),
        ] + foldable(c)
    }

    /// Les lignes propres à un appareil pliable : l'écran en service et la caméra retenue.
    private static func foldable(_ c: DeviceCapabilities) -> [CapabilityLine] {
        var lines: [CapabilityLine] = []
        if let display = c.display {
            lines.append(CapabilityLine(id: 9, title: T("Écran en service", "Display in use"), value: display, available: true,
                                        note: T("Le pli sert à la mise en page et à la géométrie du rendu. Ce n'est pas une optique : il ne sépare pas les images des deux yeux.",
                                                "The fold is used for layout and render geometry. It is not an optical device: it does not separate the pictures of the two eyes.")))
        }
        if let camera = c.camera {
            lines.append(CapabilityLine(id: 10, title: T("Caméra du suivi", "Tracking camera"), value: camera, available: true))
        }
        if let lens = c.lens {
            lines.append(CapabilityLine(id: 11, title: T("Place de l'objectif", "Lens position"), value: lens, available: true))
        }
        return lines
    }
}
