import HeadTracking
import Observation
import Projection
import SwiftUI
import UIKit
import simd

/// L'état de l'app : les réglages, les capteurs, et le lien entre eux et la fenêtre 3D.
@Observable
final class AppModel {
    @ObservationIgnored let rig: WindowRig
    @ObservationIgnored let tracker = HeadTracker()
    @ObservationIgnored let tilt = TiltSensor()
    @ObservationIgnored private let store = UserDefaults.standard

    // MARK: Les modules

    /// La pièce : c'est par elle que les modules posent leurs objets et règlent la lumière.
    @ObservationIgnored let stage: RoomStage
    /// Les achats.
    @ObservationIgnored let shop: Shop
    /// L'horloge.
    @ObservationIgnored let clock: ClockDesk
    /// L'aquarium.
    @ObservationIgnored let aquarium: AquariumDesk
    /// Le minuteur et l'alarme.
    @ObservationIgnored let timer: TimerDesk
    /// Les photos accrochées aux murs.
    @ObservationIgnored let photos: PhotoDesk
    /// Les objets 3D importés par l'utilisateur.
    @ObservationIgnored let models: ModelDesk
    /// Le mode concentration.
    @ObservationIgnored let focus: FocusDesk
    /// Le petit personnage.
    @ObservationIgnored let companion: CompanionDesk
    /// La pièce vivante : météo, lumière du jour, rendez-vous, musique.
    @ObservationIgnored let living: LivingDesk
    /// Le mode nuit.
    @ObservationIgnored let night: NightDesk
    /// Le déplacement des objets au doigt.
    @ObservationIgnored let arranger: Arranger
    var light: LightDirector { stage.light }

    // MARK: Les réglages (gardés d'un lancement à l'autre)

    /// Le suivi de la tête. Coupé, la caméra n'est pas utilisée du tout.
    var trackingEnabled: Bool { didSet { store.set(trackingEnabled, forKey: "trackingEnabled"); applyTracking(); updateRig() } }
    /// Écran toujours allumé : pour servir de réveil de bureau.
    var keepAwake: Bool { didSet { store.set(keepAwake, forKey: "keepAwake"); applyAwake() } }
    /// La profondeur de la pièce, en multiple du grand côté de la fenêtre.
    var depth: Double { didSet { store.set(depth, forKey: "depth"); updateRig() } }
    /// La force de l'effet (1 : perspective exacte).
    var strength: Double { didSet { store.set(strength, forKey: "strength"); updateRig() } }
    /// Correction de la distance mesurée (1 : telle quelle).
    var distanceScale: Double { didSet { store.set(distanceScale, forKey: "distanceScale"); updateRig() } }
    /// Décalage du centre, en centimètres.
    var centerX: Double { didSet { store.set(centerX, forKey: "centerX"); updateRig() } }
    var centerY: Double { didSet { store.set(centerY, forKey: "centerY"); updateRig() } }
    /// Ne pas essayer le capteur de profondeur : caméra ordinaire tout de suite.
    var plainCamera: Bool { didSet { store.set(plainCamera, forKey: "plainCamera"); restartTracking() } }
    var onboardingDone: Bool { didSet { store.set(onboardingDone, forKey: "onboardingDone"); applyTracking() } }
    /// Le décor (un identifiant de `Catalog.decors`).
    private(set) var decorID: String

    // MARK: L'état du moment

    /// La page du panneau de réglages ouverte (`nil` : panneau fermé).
    var panel: PanelPage?
    var source: HeadTracker.Source = .none
    var cameraDenied = false
    var faceVisible = false
    /// La distance des yeux à la caméra, en centimètres.
    var eyeDistance: Int?
    /// L'angle entre l'écran et le bureau, en degrés.
    var elevation = 70
    var tiltAvailable = false
    var posture: Posture = .single { didSet { if oldValue != posture { updateRig() } } }
    var hingeAngle: Double? { didSet { if oldValue != hingeAngle { updateRig() } } }
    /// La taille de la fenêtre, en millimètres.
    var windowMillimeters = CGSize(width: 70, height: 150)
    var pointsPerMeter: CGFloat = 6000

    @ObservationIgnored private var stageSize = CGSize(width: 390, height: 844)
    @ObservationIgnored private var rotation = InterfaceRotation.portrait
    /// Le sens de l'écran d'après la gravité, quand celui qu'annonce l'interface ne vaut rien (iPhone Duo).
    @ObservationIgnored private var settledRotation: InterfaceRotation?
    /// iPhone Duo à moitié plié : la caméra est sur la moitié couchée sur le bureau, pas sur celle qu'on regarde.
    private(set) var cameraOnDeck = false
    @ObservationIgnored private var gravity: Vec3?
    @ObservationIgnored private var active = false
    /// Pour les captures : l'angle est imposé.
    @ObservationIgnored private var forcedElevation: Float?

    init() {
        let rig = WindowRig()
        self.rig = rig
        let stage = RoomStage(rig: rig)
        let shop = Shop()
        self.stage = stage
        self.shop = shop
        clock = ClockDesk(stage: stage, shop: shop)
        aquarium = AquariumDesk(stage: stage, shop: shop)
        timer = TimerDesk(stage: stage, shop: shop)
        photos = PhotoDesk(stage: stage, shop: shop)
        models = ModelDesk(stage: stage, shop: shop)
        focus = FocusDesk(stage: stage, shop: shop)
        companion = CompanionDesk(stage: stage, shop: shop)
        living = LivingDesk(stage: stage, shop: shop)
        night = NightDesk(stage: stage, shop: shop)
        arranger = Arranger(stage: stage)
        decorID = store.string(forKey: "decor") ?? Catalog.baseDecors[0].id
        trackingEnabled = store.object(forKey: "trackingEnabled") as? Bool ?? true
        keepAwake = store.object(forKey: "keepAwake") as? Bool ?? true
        depth = store.object(forKey: "depth") as? Double ?? 0.8
        strength = store.object(forKey: "strength") as? Double ?? 1
        distanceScale = store.object(forKey: "distanceScale") as? Double ?? 1
        centerX = store.double(forKey: "centerX")
        centerY = store.double(forKey: "centerY")
        plainCamera = store.bool(forKey: "plainCamera")
        onboardingDone = store.bool(forKey: "onboardingDone")
        if let span = store.object(forKey: "referenceSpan") as? Double { tracker.estimator.referenceSpan = Float(span) }
        tiltAvailable = tilt.isAvailable

        tracker.onSample = { [weak self] sample in
            guard let self else { return }
            self.rig.feed(sample)
            let seen = sample != nil
            if seen != self.faceVisible {
                self.faceVisible = seen
                self.stage.setFaceVisible(seen)
            }
            let distance = sample.map { Int(($0.eye.z * Float(self.distanceScale) * 100).rounded()) }
            if distance != self.eyeDistance { self.eyeDistance = distance }
        }
        tracker.onSource = { [weak self] in self?.source = $0 }
        tracker.onFailure = { [weak self] failure in
            if failure == .denied { self?.cameraDenied = true }
        }
        tilt.onGravity = { [weak self] g in
            self?.gravity = g
            self?.updateRig()
        }
        connectModules()
        readLaunchArguments()
        applyDecor()
        updateRig()
    }

    // MARK: Les modules entre eux

    /// Ce qui a sonné en dernier : pour savoir, à l'arrêt, si c'était l'alarme du matin.
    @ObservationIgnored private var lastRing: Ringing?
    @ObservationIgnored private var heartbeat: Timer?

    /// Relie les modules : chacun ignore les autres, c'est ici qu'ils se parlent.
    private func connectModules() {
        // Concentration : la lumière baisse et se réchauffe pendant les pauses, le personnage travaille puis s'étire.
        focus.onPhaseChange = { [weak self] phase in
            guard let self else { return }
            self.stage.light.focusBreak = phase == .rest
            switch phase {
            case .work: self.companion.activity = .working
            case .rest: self.companion.activity = .resting
            case .idle: self.companion.activity = .free
            }
        }
        // Nuit : l'aquarium se calme, le personnage dort, et le réveil en douceur connaît l'heure de l'alarme.
        night.nextAlarm = { [weak self] in self?.timer.nextAlarmDate }
        night.onChange = { [weak self] on in
            self?.aquarium.calm = on
            self?.companion.night = on
            self?.updateRig()
        }
        timer.onRing = { [weak self] ringing in self?.lastRing = ringing }
        timer.onStop = { [weak self] in
            guard let self else { return }
            if self.lastRing == .alarm { self.night.alarmStopped() }
            self.lastRing = nil
        }
        // Un battement par seconde pour tout ce qui suit l'heure.
        let beat = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(beat, forMode: .common)
        heartbeat = beat
        // Une séance de concentration reprise au lancement : la lumière et le personnage la rejoignent.
        if focus.phase != .idle { focus.onPhaseChange?(focus.phase) }
    }

    private func tick() {
        guard active else { return }
        let now = Date()
        timer.tick(now)
        photos.tick(now)
        focus.tick(now)
        living.tick(now)
        night.tick(now)
    }

    // MARK: Le décor

    /// Change de décor, si l'utilisateur y a droit (sinon, la page d'achat s'ouvre).
    func chooseDecor(_ entry: DecorEntry) {
        guard shop.require(entry.access) else { return }
        decorID = entry.id
        store.set(decorID, forKey: "decor")
        applyDecor()
    }

    private func applyDecor() {
        let entry = Catalog.decor(decorID)
        stage.light.mood = entry.mood
        stage.setDecor(entry.make)
    }

    // MARK: La vie de l'app

    func setActive(_ on: Bool) {
        active = on
        if on { tilt.start() } else { tilt.stop() }
        living.setActive(on)
        night.setActive(on)
        if on { tick() }
        applyTracking()
        applyAwake()
    }

    private func applyAwake() {
        UIApplication.shared.isIdleTimerDisabled = active && keepAwake
    }

    private func applyTracking() {
        tracker.prefersCamera = plainCamera
        if active, trackingEnabled, onboardingDone, !cameraDenied {
            tracker.start()
        } else {
            tracker.stop()
            rig.feed(nil)
            if faceVisible {
                faceVisible = false
                stage.setFaceVisible(false)
            }
            if eyeDistance != nil { eyeDistance = nil }
        }
    }

    private func restartTracking() {
        tracker.stop()
        applyTracking()
    }

    // MARK: La fenêtre

    /// La vue 3D a changé de taille ou d'orientation.
    func stageResized(_ size: CGSize, orientation: UIInterfaceOrientation, screen: UIScreen) {
        stageSize = size
        pointsPerMeter = Device.pointsPerMeter(screen: screen)
        switch orientation {
        case .landscapeLeft: rotation = .landscapeLeft
        case .landscapeRight: rotation = .landscapeRight
        case .portraitUpsideDown: rotation = .upsideDown
        default: rotation = .portrait
        }
        updateRig()
    }

    /// Tout ce que la fenêtre doit savoir, recalculé à chaque changement.
    private func updateRig() {
        var inputs = WindowRig.Inputs()
        let width = Float(stageSize.width / pointsPerMeter), height = Float(stageSize.height / pointsPerMeter)
        inputs.size = Vec2(width, height)
        let mm = CGSize(width: CGFloat(width * 1000).rounded(), height: CGFloat(height * 1000).rounded())
        if mm != windowMillimeters { windowMillimeters = mm }

        // Sur l'iPhone Duo, l'orientation annoncée par l'interface ne dit pas comment le capteur est posé : c'est la
        // gravité qui donne le sens (le bas de l'image est toujours vers le bas).
        var turn = rotation
        if hingeAngle != nil {
            if let gravity { settledRotation = InterfaceRotation.settling(gravity, keeping: settledRotation) }
            turn = settledRotation ?? rotation
        }
        let measured = gravity.map { ScreenPose(gravity: turn.toInterface($0)) }
        var onDeck = false
        if let forcedElevation {
            inputs.pose = ScreenPose(elevation: forcedElevation)
        } else if posture == .stand, let hinge = hingeAngle {
            // La moitié basse est couchée sur le bureau : c'est la charnière qui donne l'angle de la moitié relevée.
            let fromHinge = Float((180 - min(150, max(40, hinge))) * .pi / 180)
            var roll: Float = 0
            if let measured {
                if abs(measured.elevation - fromHinge) < 25 * .pi / 180, measured.elevation > 30 * .pi / 180 {
                    // Le capteur d'inclinaison (et la caméra, à côté de lui) est sur la moitié relevée. Il dit en plus
                    // si le bureau penche un peu sur le côté.
                    if abs(measured.roll) < 10 * .pi / 180 { roll = measured.roll }
                } else if measured.elevation < 20 * .pi / 180 {
                    // Il est à plat : c'est l'autre moitié qu'on regarde, la caméra voit le plafond.
                    onDeck = true
                }
            }
            inputs.pose = ScreenPose(elevation: fromHinge, roll: roll)
        } else if let measured {
            inputs.pose = measured
        }
        let degrees = Int((inputs.pose.elevation * 180 / .pi).rounded())
        if degrees != elevation { elevation = degrees }

        if onDeck {
            inputs.mount = .deck(lateral: 0, fromHinge: height * 0.5)
        } else {
            let edge: CameraMount.Edge
            switch turn {
            case .portrait: edge = .top
            case .landscapeRight: edge = .left
            case .landscapeLeft: edge = .right
            case .upsideDown: edge = .bottom
            }
            inputs.mount = .onEdge(edge, width: width, height: height)
        }
        if cameraOnDeck != onDeck { cameraOnDeck = onDeck }
        // Suivi allumé mais personne en vue : la vue se promène doucement, la profondeur se voit quand même.
        inputs.sway = trackingEnabled && swayAllowed && !night.active
        if tracker.seenFromBelow != onDeck { tracker.seenFromBelow = onDeck }
        inputs.adjustment = EyeAdjustment(distanceScale: Float(distanceScale),
                                          center: Vec2(Float(centerX) / 100, Float(centerY) / 100), strength: Float(strength))
        inputs.depthFactor = Float(depth)
        rig.set(inputs)
    }

    // MARK: Le diagnostic

    /// Ce que les capteurs disent en ce moment, pour la page de réglages : de quoi comprendre, sur une capture, pourquoi
    /// l'effet serait faux sur un appareil qu'on n'a pas sous la main.
    var diagnosticLines: [String] {
        func f(_ v: Float) -> String { String(format: "%+.2f", v) }
        var lines: [String] = []
        lines.append("interface \(rotation) / capteur " + (settledRotation.map { "\($0)" } ?? "-"))
        if let g = gravity {
            lines.append("gravité \(f(g.x)) \(f(g.y)) \(f(g.z))")
        } else {
            lines.append("gravité -")
        }
        let hinge: String = hingeAngle.map { "\(Int($0.rounded()))°" } ?? "-"
        lines.append("charnière \(hinge) / pose \(posture) / écran \(elevation)°")
        lines.append("fenêtre \(Int(windowMillimeters.width)) x \(Int(windowMillimeters.height)) mm / caméra " + (cameraOnDeck ? "à plat" : "sur la vitre"))
        lines.append("suivi " + tracker.diagnostics)
        let view = rig.viewpoint()
        let eye: Vec3 = (view.eye - view.window.center) * 100
        lines.append("oeil \(f(simd_dot(eye, view.window.right))) \(f(simd_dot(eye, view.window.up))) \(f(simd_dot(eye, view.window.normal))) cm")
        return lines
    }

    // MARK: La calibration

    /// L'appareil est posé à plat, écran vers le haut : l'inclinaison est remise à zéro.
    func calibrateTilt() -> Bool {
        tilt.calibrateFlat()
    }

    func resetTilt() {
        tilt.calibration = nil
    }

    var tiltCalibrated: Bool { tilt.calibration != nil }

    /// La position actuelle de la tête devient « bien en face ».
    func recenter() -> Bool {
        guard let (eye, window) = rig.measuredEye() else { return false }
        let delta = WindowRig.restEye(for: window) - eye
        centerX = Double(max(-20, min(20, simd_dot(delta, window.right) * 100)))
        if case .deck = currentMount {
            centerY = Double(max(-20, min(20, -delta.z * 100)))
        } else {
            centerY = Double(max(-20, min(20, simd_dot(delta, window.up) * 100)))
        }
        return true
    }

    private var currentMount: CameraMount {
        cameraOnDeck ? .deck(lateral: 0, fromHinge: 0) : .window(offset: .zero)
    }

    func resetCenter() {
        centerX = 0
        centerY = 0
    }

    /// « Je suis à 55 cm » : étalonne la distance de la caméra ordinaire.
    func calibrateDistance() -> Bool {
        guard tracker.calibrateReferenceDistance() else { return false }
        store.set(Double(tracker.estimator.referenceSpan), forKey: "referenceSpan")
        distanceScale = 1
        return true
    }

    /// Glisser le doigt pour jeter un œil, quand le suivi est coupé : la largeur de l'écran vaut 40 cm de déplacement.
    func peek(_ translation: CGSize?) {
        guard let translation, stageSize.width > 0 else {
            rig.setPeek(.zero)
            return
        }
        let reach: CGFloat = 0.4
        // Le doigt joue la tête : à droite, on découvre le mur gauche ; vers le haut, on voit le sol de plus haut.
        rig.setPeek(Vec2(Float(translation.width / stageSize.width * reach), Float(-translation.height / stageSize.width * reach)))
    }

    // MARK: Les captures

    /// Arguments de lancement pour les captures et les démonstrations (compilation DEBUG seulement) :
    /// `-eye "x,y,z"` impose la position des yeux dans la pièce, en centimètres (« n22 » pour −22) ; `-elevation 70` impose l'angle de l'écran ;
    /// `-hinge 110` simule la charnière ; `-skipIntro YES` passe l'accueil ; `-decor zen` et `-clock flip` choisissent le
    /// décor et l'horloge ; `-time 10:09` fige l'heure ; `-panel clock` ouvre une page du panneau ; `-pro YES` débloque tout ;
    /// `-sweep YES` promène le point de vue pour filmer l'effet.
    private func readLaunchArguments() {
        #if DEBUG
        if let text = store.string(forKey: "eye") {
            // « n22 » vaut −22 : un argument de lancement ne peut pas commencer par un signe moins.
            let parts = text.split(separator: ",").compactMap { Float($0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "n", with: "-")) }
            if parts.count == 3 { rig.force(eye: Vec3(parts[0], parts[1], parts[2]) / 100) }
        }
        if let degrees = store.object(forKey: "elevation") as? Double ?? store.string(forKey: "elevation").flatMap(Double.init) {
            forcedElevation = Float(degrees * .pi / 180)
        }
        if let hinge = store.string(forKey: "hinge").flatMap(Double.init) { debugHinge = hinge }
        if store.bool(forKey: "skipIntro") { onboardingDone = true }
        if let decor = store.string(forKey: "decor"), Catalog.decors.contains(where: { $0.id == decor }) { decorID = decor }
        if let style = store.string(forKey: "clock") { clock.force(style) }
        if let time = store.string(forKey: "time") {
            let parts = time.split(separator: ":").compactMap { Int($0) }
            if parts.count >= 2 {
                // Un samedi 5 décembre, pour que la date aussi soit toujours la même.
                var day = DateComponents(year: 2026, month: 12, day: 5, hour: parts[0], minute: parts[1])
                day.second = parts.count > 2 ? parts[2] : 30
                ClockSource.frozen = Calendar.current.date(from: day)
            }
        }
        if let page = store.string(forKey: "panel").flatMap(PanelPage.init(rawValue:)) { panel = page }
        if store.bool(forKey: "sweep") { startSweep() }
        // Les modules, pour les captures : chacun se montre dans un état imposé, sans achat ni autorisation.
        if store.bool(forKey: "aquarium") { aquarium.force(true) }
        if let state = store.string(forKey: "companion") { companion.force(true, state: state == "idle" ? nil : state) }
        if store.bool(forKey: "night") { night.force(true) }
        if store.bool(forKey: "models") { models.forceSample() }
        if let seconds = store.string(forKey: "countdown").flatMap(Double.init) { timer.force(remaining: seconds, of: max(seconds, 300)) }
        if store.bool(forKey: "effect") { timer.previewEffect() }
        if store.bool(forKey: "stats") { focus.stats.fillSample() }
        if let phase = store.string(forKey: "focus").flatMap(FocusDesk.Phase.init(rawValue:)) { focus.force(phase, remaining: 754, round: 2) }
        living.readLaunchArguments()
        #endif
    }

    #if DEBUG
    /// `-sweep YES` : le point de vue se promène tout seul de gauche à droite, pour filmer l'effet sans visage.
    private func startSweep() {
        let start = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [rig] _ in
            let a = Float(CACurrentMediaTime() - start) * 2 * .pi / 8
            rig.setPeek(Vec2(0.17 * sin(a), 0.035 * sin(a * 0.5 + 1)))
        }
        RunLoop.main.add(timer, forMode: .common)
    }
    #endif

    /// La vue se promène quand le suivi ne voit personne. Pas pendant les captures, qui doivent rester les mêmes.
    @ObservationIgnored private var swayAllowed: Bool = {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "sway")
        #else
        return true
        #endif
    }()

    /// Une charnière simulée, pour le simulateur.
    @ObservationIgnored var debugHinge: Double?
}
