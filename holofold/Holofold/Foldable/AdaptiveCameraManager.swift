import ARKit
import AVFoundation
import AVKit
import UIKit

// MARK: - La caméra qui regarde le spectateur
//
// Un appareil pliable a plusieurs caméras, et celle qui fait face au spectateur n'est pas la même appareil ouvert
// et appareil fermé. Rien n'est supposé :
// - les caméras sont demandées au système (`AVCaptureDevice.DiscoverySession`) ;
// - laquelle regarde le spectateur est demandé au système (`AVCaptureDeviceDirectionCoordinator`, iOS 27.1), par
//   rapport à la vue qui montre la scène ;
// - le suivi du visage en 3D d'ARKit n'est retenu que si ARKit l'annonce (`isSupported`) ET s'il sait travailler
//   avec le type de la caméra retenue (`supportedVideoFormats`). Sinon c'est la caméra ordinaire, analysée par
//   Vision ; et sans caméra du tout, l'inclinaison de l'appareil.
// Une seule caméra sert à la fois : le suivi n'est jamais lancé sur deux caméras en même temps.

/// Une caméra de l'appareil, réduite à ce qui sert à la choisir.
struct CameraCandidate: Equatable {
    var uniqueID: String
    /// Le type d'appareil de capture (la valeur brute d'`AVCaptureDevice.DeviceType`).
    var type: String
    /// Vrai si le système la range à l'avant de l'appareil.
    var front: Bool
    var name: String
}

/// La caméra retenue pour suivre le visage.
struct CameraChoice: Equatable {
    enum Basis: String, Equatable {
        /// Le système dit que cette caméra regarde le spectateur, pour la vue qui montre la scène.
        case direction
        /// Le système ne dit rien de la direction : c'est la caméra avant habituelle.
        case front
        /// Aucune caméra utilisable.
        case none
    }

    /// L'identifiant de la caméra, ou `nil` pour laisser le système donner la caméra avant par défaut.
    var uniqueID: String?
    var type = ""
    var name = ""
    /// Le suivi du visage en 3D d'ARKit sait-il travailler avec cette caméra ?
    var depth = false
    var basis = Basis.none

    static let none = CameraChoice()
}

final class AdaptiveCameraManager {
    /// Appelé sur le fil principal quand la caméra à utiliser change.
    var onChange: ((CameraChoice) -> Void)?

    private(set) var choice = CameraChoice.none
    private(set) var candidates: [CameraCandidate] = []
    private(set) var forward: [CameraCandidate] = []
    /// Vrai une fois que le système a dit quelles caméras regardent le spectateur.
    private(set) var directionKnown = false

    /// Le coordinateur de direction (iOS 27.1). Gardé sans son type pour rester compilable avant iOS 27.1.
    private var coordinator: AnyObject?
    private var observers: [NSObjectProtocol] = []

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // MARK: Le choix (sans matériel : c'est ce que les essais vérifient)

    /// L'ordre de préférence entre les types de caméra : le capteur de profondeur d'abord, puis le grand-angle.
    private static func rank(_ type: String) -> Int {
        if type == AVCaptureDevice.DeviceType.builtInTrueDepthCamera.rawValue { return 0 }
        if type == AVCaptureDevice.DeviceType.builtInWideAngleCamera.rawValue { return 1 }
        return 2
    }

    /// La caméra à utiliser.
    /// - `forward` : les caméras que le système dit tournées vers le spectateur ; vide s'il ne le dit pas.
    /// - `directionKnown` : vrai si le système a répondu à la question.
    /// - `all` : toutes les caméras trouvées.
    /// - `faceTracking` : ARKit annonce-t-il le suivi du visage sur cet appareil ?
    /// - `faceTrackingTypes` : les types de caméra avec lesquels ARKit sait le faire.
    static func choose(forward: [CameraCandidate], directionKnown: Bool, all: [CameraCandidate],
                       faceTracking: Bool, faceTrackingTypes: Set<String>) -> CameraChoice {
        func made(_ c: CameraCandidate, _ basis: CameraChoice.Basis) -> CameraChoice {
            // Si ARKit ne dit pas avec quelles caméras il travaille, on ne peut pas lui en attribuer une autre que
            // la caméra avant habituelle.
            let depth = faceTracking && (faceTrackingTypes.isEmpty ? basis == .front : faceTrackingTypes.contains(c.type))
            return CameraChoice(uniqueID: c.uniqueID, type: c.type, name: c.name, depth: depth, basis: basis)
        }
        // Une caméra à la fois, et de préférence une que le système dit tournée vers le spectateur.
        if directionKnown, let best = forward.min(by: { rank($0.type) < rank($1.type) }) {
            return made(best, .direction)
        }
        // Le système ne désigne aucune caméra (il ne répond pas, ou sa réponse est vide) : on garde la caméra avant
        // habituelle. Si elle ne voit personne, le suivi le dira et la vue restera à sa place de repos.
        let fronts = all.filter { $0.front }
        guard let best = fronts.min(by: { rank($0.type) < rank($1.type) }) else { return .none }
        return made(best, .front)
    }

    // MARK: Le matériel

    private static var deviceTypes: [AVCaptureDevice.DeviceType] {
        var types: [AVCaptureDevice.DeviceType] = [.builtInTrueDepthCamera, .builtInWideAngleCamera, .builtInUltraWideCamera]
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            types.append(.builtInOuterUltraWideCamera)
            types.append(.builtInInnerUltraWideCamera)
        }
        #endif
        return types
    }

    /// Les types de caméra avec lesquels ARKit sait suivre un visage sur cet appareil.
    static func faceTrackingTypes() -> Set<String> {
        guard ARFaceTrackingConfiguration.isSupported else { return [] }
        return Set(ARFaceTrackingConfiguration.supportedVideoFormats.map { $0.captureDeviceType.rawValue })
    }

    /// Cherche les caméras et suit, pour la vue donnée, celles qui regardent le spectateur.
    /// À appeler sur le fil principal, une fois la vue créée.
    func attach(to view: UIView) {
        discover()
        #if DUO_SDK
        if #available(iOS 27.1, *), coordinator == nil {
            coordinator = AVCaptureDeviceDirectionCoordinator(view: view, deviceTypes: AdaptiveCameraManager.deviceTypes) { [weak self] map in
                self?.directions(map)
            }
        }
        #endif
        if observers.isEmpty {
            // Une caméra branchée ou retirée : on refait la liste.
            let center = NotificationCenter.default
            for name in ["AVCaptureDeviceWasConnectedNotification", "AVCaptureDeviceWasDisconnectedNotification"] {
                observers.append(center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                    self?.discover()
                })
            }
        }
        resolve()
    }

    private func discover() {
        let session = AVCaptureDevice.DiscoverySession(deviceTypes: AdaptiveCameraManager.deviceTypes, mediaType: .video, position: .unspecified)
        candidates = session.devices.map {
            CameraCandidate(uniqueID: $0.uniqueID, type: $0.deviceType.rawValue, front: $0.position == .front, name: $0.localizedName)
        }
        resolve()
    }

    #if DUO_SDK
    @available(iOS 27.1, *)
    private func directions(_ map: AVCaptureDeviceDirectionMap) {
        directionKnown = true
        forward = map.forwardFacingDeviceDescriptors.filter { $0.mediaTypes.contains(.video) }.map {
            CameraCandidate(uniqueID: $0.uniqueID, type: $0.deviceType.rawValue, front: $0.position == .front, name: $0.localizedName)
        }
        resolve()
    }
    #endif

    private func resolve() {
        let new = AdaptiveCameraManager.choose(forward: forward, directionKnown: directionKnown, all: candidates,
                                               faceTracking: ARFaceTrackingConfiguration.isSupported,
                                               faceTrackingTypes: AdaptiveCameraManager.faceTrackingTypes())
        guard new != choice else { return }
        choice = new
        onChange?(new)
    }

    /// Une ligne pour le diagnostic : quelle caméra, et sur quoi repose le choix.
    var summary: String {
        switch choice.basis {
        case .none:
            return T("aucune caméra tournée vers vous", "no camera facing you")
        case .direction:
            return choice.name + " · " + T("désignée par le système", "designated by the system")
        case .front:
            return choice.name + " · " + T("caméra avant par défaut", "default front camera")
        }
    }
}
