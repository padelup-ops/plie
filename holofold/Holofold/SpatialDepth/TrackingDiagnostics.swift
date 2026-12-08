import SwiftUI
import simd

// MARK: - Le diagnostic

/// Une photo de tout le système à un instant : le suivi, les caméras, les performances.
struct DiagnosticsSnapshot {
    var tracking = TrackingSnapshot()
    var performance = PerformanceSnapshot()
    var frame: SpatialFrame?
    var thermal = ProcessInfo.ThermalState.nominal
}

/// Relève l'état du système cinq fois par seconde pour l'interface. Le suivi et le dessin tournent bien plus
/// vite, chacun sur son fil : l'interface ne les suit pas image par image, elle vient lire où ils en sont.
final class TrackingDiagnostics: ObservableObject {
    @Published private(set) var snapshot = DiagnosticsSnapshot()

    private weak var tracker: HeadTrackingEngine?
    private weak var engine: SpatialDepthEngine?
    private var timer: Timer?
    private var users = 0

    func attach(tracker: HeadTrackingEngine, engine: SpatialDepthEngine) {
        self.tracker = tracker
        self.engine = engine
    }

    /// Un écran de plus a besoin des relevés. Ils ne tournent que tant que quelqu'un les regarde.
    func retain() {
        users += 1
        guard timer == nil else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func release() {
        users = max(0, users - 1)
        guard users == 0 else { return }
        timer?.invalidate()
        timer = nil
    }

    private func refresh() {
        guard let tracker, let engine else { return }
        snapshot = DiagnosticsSnapshot(tracking: tracker.snapshot(), performance: engine.monitor.snapshot(),
                                       frame: engine.lastFrame(), thermal: ProcessInfo.processInfo.thermalState)
    }

    /// La qualité du suivi, de 0 à 1 : la confiance de la source, rabaissée quand la pièce est sombre, quand la
    /// distance n'est qu'estimée, ou quand le visage vient de revenir.
    static func quality(_ t: TrackingSnapshot) -> Float {
        guard let sample = t.sample else { return 0 }
        switch t.state {
        case .unavailable, .initializing, .lost: return 0
        case .tracking, .limited, .recovering: break
        }
        var q = max(0, min(1, sample.confidence))
        if sample.lowLight { q *= 0.6 }
        if sample.source == .estimated { q *= 0.8 }
        if t.state == .recovering { q *= 0.7 }
        return q
    }

    static func name(_ state: TrackingState) -> String {
        switch state {
        case .unavailable: return T("indisponible", "unavailable")
        case .initializing: return T("démarrage", "starting")
        case .tracking: return T("suivi", "tracking")
        case .limited: return T("limité", "limited")
        case .lost: return T("visage perdu", "face lost")
        case .recovering: return T("reprise", "recovering")
        }
    }

    static func name(_ source: EyeSource?) -> String {
        switch source {
        case .measured: return T("yeux mesurés en 3D", "eyes measured in 3D")
        case .estimated: return T("distance estimée", "distance estimated")
        case .simulated: return T("visage simulé", "simulated face")
        case .tilt: return T("inclinaison de l'appareil", "device tilt")
        case nil: return T("point de vue par défaut", "default viewpoint")
        }
    }
}
