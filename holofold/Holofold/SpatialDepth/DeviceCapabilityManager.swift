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
        c.maximumFramesPerSecond = screen.maximumFramesPerSecond
        c.nativePixels = SIMD2<Float>(Float(screen.nativeBounds.width), Float(screen.nativeBounds.height))
        c.nativeScale = Float(screen.nativeScale)
        let density = ScreenCalibrationEngine.density(machine: c.machine, scale: c.nativeScale,
                                                      pad: UIDevice.current.userInterfaceIdiom == .pad)
        c.pixelsPerInch = density.pixelsPerInch
        c.densityVerified = density.verified
        #if DUO_SDK
        if #available(iOS 27.1, *) { c.hingeAPI = true }
        #endif
        c.thermal = ProcessInfo.processInfo.thermalState
        c.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        return c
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
        ]
    }
}
