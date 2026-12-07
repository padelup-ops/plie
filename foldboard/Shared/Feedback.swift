import AVFoundation
import AudioToolbox
import CoreHaptics
import UIKit

/// Les sons de frappe et les vibrations.
final class KBFeedback {
    static let shared = KBFeedback()
    private var ids: [KBSound: SystemSoundID] = [:]
    private var haptic = UIImpactFeedbackGenerator(style: .light)
    private var heavy = UIImpactFeedbackGenerator(style: .medium)

    private init() {
        for s in KBSound.allCases where s != .off {
            guard let url = Bundle.main.url(forResource: s.rawValue, withExtension: "wav") else { continue }
            var id: SystemSoundID = 0
            if AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError { ids[s] = id }
        }
    }

    func prepare() {
        haptic.prepare()
    }

    /// À chaque apparition du clavier : des vibrations neuves, rattachées au clavier affiché. Un générateur gardé
    /// d'une apparition à l'autre finit parfois par ne plus vibrer du tout (« ça vibre, puis plus, puis de nouveau »).
    func attach(to view: UIView) {
        allowDuringRecording()
        if #available(iOS 17.5, *) {
            unhook(from: attached)
            unhook(from: view)
            haptic = UIImpactFeedbackGenerator(style: .light, view: view)
            heavy = UIImpactFeedbackGenerator(style: .medium, view: view)
            attached = view
            viewBound = true
        } else {
            haptic = UIImpactFeedbackGenerator(style: .light)
            heavy = UIImpactFeedbackGenerator(style: .medium)
        }
        haptic.prepare()
    }

    /// Un générateur rattaché à une vue y reste accroché, et la vue le retient. Le clavier est maintenant le même
    /// d'une apparition à l'autre : sans ce décrochage, deux générateurs de plus s'y empilaient à chaque apparition
    /// et après chaque pause, par dizaines au fil de la journée, et les vibrations finissaient par se taire.
    private func unhook(from view: UIView?) {
        guard #available(iOS 17.5, *), let view else { return }
        for i in view.interactions where i is UIFeedbackGenerator { view.removeInteraction(i) }
    }

    /// Banc d'essai : combien de générateurs de vibration sont accrochés à cette vue (deux au plus).
    func hookedCount(on view: UIView) -> Int {
        view.interactions.filter { $0 is UIFeedbackGenerator }.count
    }

    /// Banc d'essai : comme après une longue pause, les générateurs sont refaits au prochain appui.
    func probeStale() { lastTap = -1000 }

    private weak var attached: UIView?
    /// Les vibrations sont rattachées à une vue : si elle n'est plus à l'écran, elles ne vibrent plus.
    private var viewBound = false

    /// Le clavier s'en va : les vibrations ne le retiennent plus (de nouvelles seront rattachées à la prochaine apparition).
    func detach(from view: UIView) {
        guard attached === view else { return }
        unhook(from: view)
        haptic = UIImpactFeedbackGenerator(style: .light)
        heavy = UIImpactFeedbackGenerator(style: .medium)
        attached = nil
        viewBound = false
    }

    /// iOS coupe les vibrations et les sons du système tant qu'un micro est ouvert (la dictée, une app qui enregistre) :
    /// c'est le « ça vibre, puis plus, puis de nouveau ». On les garde.
    private func allowDuringRecording() {
        try? AVAudioSession.sharedInstance().setAllowHapticsAndSystemSoundsDuringRecording(true)
    }

    private var lastTap: TimeInterval = 0
    /// Le clavier affiché en ce moment (mis à jour à chaque arrivée dans une fenêtre) : si la vue des vibrations n'est
    /// plus à l'écran (pli, rotation, clavier refait), elles sont rattachées à celui-ci au lieu de rester muettes (Brett).
    weak var host: UIView?
    /// Vibrer par le son système d'iOS (réglage « Autre type de vibration ») : sans réglage de force, mais iOS le joue
    /// même quand il ignore le générateur de vibrations d'un clavier.
    var useSystem = false
    /// Le relevé de diagnostic : vibrations demandées, générateurs refaits, rattachées à une vue à l'écran.
    private(set) var hapticCount = 0
    private(set) var systemSoundUsed = 0
    private var engine: CHHapticEngine?
    private var engineFailed = false

    /// Un tic Core Haptics. Faux si le moteur ne démarre pas dans le clavier (le son système prend le relais).
    private func playCore(intensity: Float, strong: Bool) -> Bool {
        guard !engineFailed else { return false }
        if engine == nil {
            guard CHHapticEngine.capabilitiesForHardware().supportsHaptics, let e = try? CHHapticEngine() else {
                engineFailed = true
                return false
            }
            e.playsHapticsOnly = true
            e.isAutoShutdownEnabled = true
            // Pas de redémarrage automatique : relancé par une vibration (le moteur restait allumé en arrière-plan).
            e.resetHandler = {}
            engine = e
        }
        guard let engine else { return false }
        let event = CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: strong ? min(1, intensity * 1.25) : intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: strong ? 0.45 : 0.7),
        ], relativeTime: 0)
        guard let pattern = try? CHHapticPattern(events: [event], parameters: []) else { return false }
        for attempt in 0..<2 {
            do {
                if attempt == 1 { try engine.start() }
                try engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
                return true
            } catch {
                if attempt == 1 { engineFailed = systemSoundUsed > 20 }
            }
        }
        return false
    }
    private(set) var remakes = 0

    /// Le clavier n'est plus affiché : le moteur Core Haptics s'arrête (il est refait à la prochaine vibration).
    func sleep() {
        engine?.stop(completionHandler: nil)
        engine = nil
    }
    var status: String {
        let bound = viewBound && attached?.window != nil
        let low = ProcessInfo.processInfo.isLowPowerModeEnabled
        let rec = AVAudioSession.sharedInstance().category == .playAndRecord || AVAudioSession.sharedInstance().category == .record
        let mode = !useSystem ? "" : (engineFailed ? " (son système)" : " (Core Haptics, son système \(systemSoundUsed))")
        return "vibrations\(mode) : \(hapticCount) demandées · refaites \(remakes) · à l'écran \(bound ? "oui" : "non") · économie d'énergie \(low ? "oui" : "non") · micro \(rec ? "ouvert" : "fermé")"
    }

    /// Un appui : le son choisi et une vibration de la force choisie.
    func tap(sound: KBSound, haptics: Double, strong: Bool = false) {
        // Le son « clic » est celui du clavier d'iOS (playInputClick) : il suit le réglage « Clics du clavier » d'iOS
        // (Réglages › Sons et vibrations) et le mode silencieux, comme le clavier d'Apple. Avant, notre propre clic
        // sonnait même quand ce réglage d'iOS était coupé, jusque dans la voiture par CarPlay (avis d'un utilisateur).
        if sound == .click {
            UIDevice.current.playInputClick()
        } else if sound != .off, let id = ids[sound] {
            AudioServicesPlaySystemSound(id)
        }
        let now = ProcessInfo.processInfo.systemUptime
        // Après une pause, un générateur neuf : un vieux générateur s'endort parfois et ne vibre plus du tout.
        let orphan = viewBound && attached?.window == nil
        // La vue des vibrations n'est plus à l'écran, mais le clavier affiché, oui : on s'y rattache.
        let shownHost = host?.window != nil ? host : nil
        let rebind = shownHost != nil && (shownHost !== attached || !viewBound || attached?.window == nil)
        if haptics > 0.01, now - lastTap > 10 || orphan || rebind {
            remakes += 1
            if #available(iOS 17.5, *), let v = (attached?.window != nil && !rebind ? attached : nil) ?? shownHost {
                if attached !== v { unhook(from: attached) }
                attached = v
                viewBound = true
                unhook(from: v)
                haptic = UIImpactFeedbackGenerator(style: .light, view: v)
                heavy = UIImpactFeedbackGenerator(style: .medium, view: v)
            } else {
                unhook(from: attached)
                haptic = UIImpactFeedbackGenerator(style: .light)
                heavy = UIImpactFeedbackGenerator(style: .medium)
                viewBound = false
            }
            allowDuringRecording()
        }
        lastTap = now
        if haptics > 0.01, useSystem {
            hapticCount += 1
            lastTap = now
            // Core Haptics d'abord : la force du curseur et un tic net, proche du clavier d'Apple. Sinon le son système
            // (une seule force, plus sourd : Brett trouvait la vibration « bizarre » et le curseur sans effet).
            if !playCore(intensity: Float(min(1, max(0.12, haptics))), strong: strong) {
                AudioServicesPlaySystemSound(haptics < 0.5 && !strong ? 1519 : 1520)
                systemSoundUsed += 1
            }
            return
        }
        if haptics > 0.01 {
            hapticCount += 1
            let g = strong ? heavy : haptic
            g.impactOccurred(intensity: CGFloat(min(1, max(0.05, haptics))))
            g.prepare()
        }
    }
}
