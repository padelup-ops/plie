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
    /// L'assistant : le personnage à qui on parle.
    @ObservationIgnored let assistant: AssistantDesk
    /// Le déplacement des objets au doigt.
    @ObservationIgnored let arranger: Arranger
    var light: LightDirector { stage.light }

    // MARK: Les réglages (gardés d'un lancement à l'autre)

    /// Le suivi de la tête. Coupé, la caméra n'est pas utilisée du tout.
    var trackingEnabled: Bool { didSet { store.set(trackingEnabled, forKey: "trackingEnabled"); applyTracking(); updateRig() } }
    /// Écran toujours allumé : pour servir de réveil de bureau.
    var keepAwake: Bool { didSet { store.set(keepAwake, forKey: "keepAwake"); applyAwake() } }
    /// Les poussières qui flottent dans la pièce : elles donnent le relief quand la tête bouge.
    var motes: Bool { didSet { store.set(motes, forKey: "motes"); stage.setMotes(motes) } }
    /// … mais seulement quand l'appareil est en charge (table de nuit), pour ne pas vider la batterie.
    var awakeOnlyCharging: Bool { didSet { store.set(awakeOnlyCharging, forKey: "awakeOnlyCharging"); applyAwake() } }
    /// L'œil suivi : le milieu des deux, ou un seul (l'illusion est plus forte un œil fermé).
    var trackedEye: TrackedEye { didSet { store.set(trackedEye.rawValue, forKey: "trackedEye"); tracker.trackedEye = trackedEye } }
    /// Le lissage du suivi, de 0 (vif) à 1 (très calme).
    var smoothing: Double { didSet { store.set(smoothing, forKey: "smoothing"); tracker.smoothing = Float(smoothing) } }
    /// La largeur du cadre noir autour de la fenêtre, en millimètres : il cache ce que le bord de l'écran coupe.
    var frameWidth: Double { didSet { store.set(frameWidth, forKey: "frameWidth") } }
    /// iPhone Duo : correction de l'angle de la pliure, en degrés, si les lignes se cassent d'une moitié à l'autre.
    var foldTrim: Double { didSet { store.set(foldTrim, forKey: "foldTrim"); updateRig() } }
    /// La pliure : automatique (d'après la charnière), toujours en deux moitiés, ou jamais.
    var foldMode: FoldMode { didSet { store.set(foldMode.rawValue, forKey: "foldMode"); updateRig() } }
    /// L'angle de la pliure réglé à la main, en degrés, quand l'iPhone ne donne pas celui de sa charnière.
    var manualHinge: Double { didSet { store.set(manualHinge, forKey: "manualHinge"); updateRig() } }
    /// La place des yeux au repos, réglée par « Calibrer » : hauteur le long de l'écran et distance, en mètres.
    private(set) var rest: Vec2? {
        didSet {
            if let rest { store.set([Double(rest.x), Double(rest.y)], forKey: "rest") } else { store.removeObject(forKey: "rest") }
            updateRig()
        }
    }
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
    var panel: PanelPage? { didSet { touched() } }
    /// Le nombre d'images par seconde demandé aux vues 3D : 120 quand quelqu'un regarde, 1 quand il n'y a personne,
    /// 0 quand la pièce n'est pas à l'écran.
    private(set) var frameRate = 120
    /// L'appareil a une charnière (iPhone Duo) : on l'a vue au moins une fois.
    private(set) var isDuo: Bool
    var source: HeadTracker.Source = .none
    var cameraDenied = false
    var faceVisible = false
    /// La distance des yeux à la caméra, en centimètres.
    var eyeDistance: Int?
    /// L'angle entre l'écran et le bureau, en degrés.
    var elevation = 70
    var tiltAvailable = false
    var posture: Posture = .single {
        didSet {
            guard oldValue != posture else { return }
            updateRig()
            applyTracking()
            touched()
        }
    }
    var hingeAngle: Double? {
        didSet {
            guard oldValue != hingeAngle else { return }
            if hingeAngle != nil, !isDuo {
                isDuo = true
                store.set(true, forKey: "duo")
            }
            updateRig()
        }
    }
    /// La taille de la fenêtre, en millimètres.
    var windowMillimeters = CGSize(width: 70, height: 150)
    var pointsPerMeter: CGFloat = 6000

    @ObservationIgnored private var stageSize = CGSize(width: 390, height: 844)
    @ObservationIgnored private var rotation = InterfaceRotation.portrait
    /// Le sens de l'écran d'après la gravité, quand celui qu'annonce l'interface ne vaut rien (iPhone Duo).
    @ObservationIgnored private var settledRotation: InterfaceRotation?
    /// iPhone Duo à moitié plié : la caméra est sur la moitié couchée sur le bureau, pas sur celle qu'on regarde.
    private(set) var cameraOnDeck = false
    /// On filme une démonstration (`-sweep YES`) : les commandes posées sur la pièce restent cachées.
    private(set) var filming = false
    @ObservationIgnored private var gravity: Vec3?
    @ObservationIgnored private var active = false
    /// La dernière fois que quelqu'un s'est manifesté : un visage, un doigt, l'appareil qu'on bouge.
    @ObservationIgnored private var lastActivity = Date()
    @ObservationIgnored private var charging = true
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
        assistant = AssistantDesk(companion: companion, timer: timer, focus: focus, night: night)
        arranger = Arranger(stage: stage)
        decorID = store.string(forKey: "decor") ?? Catalog.baseDecors[0].id
        trackingEnabled = store.object(forKey: "trackingEnabled") as? Bool ?? true
        keepAwake = store.object(forKey: "keepAwake") as? Bool ?? true
        motes = store.object(forKey: "motes") as? Bool ?? true
        awakeOnlyCharging = store.object(forKey: "awakeOnlyCharging") as? Bool ?? true
        trackedEye = store.string(forKey: "trackedEye").flatMap(TrackedEye.init(rawValue:)) ?? .both
        smoothing = store.object(forKey: "smoothing") as? Double ?? 0.5
        frameWidth = store.double(forKey: "frameWidth")
        foldTrim = store.double(forKey: "foldTrim")
        foldMode = store.string(forKey: "foldMode").flatMap(FoldMode.init(rawValue:)) ?? .auto
        manualHinge = store.object(forKey: "manualHinge") as? Double ?? 90
        isDuo = store.bool(forKey: "duo")
        depth = store.object(forKey: "depth") as? Double ?? 0.8
        strength = store.object(forKey: "strength") as? Double ?? 1
        distanceScale = store.object(forKey: "distanceScale") as? Double ?? 1
        centerX = store.double(forKey: "centerX")
        centerY = store.double(forKey: "centerY")
        plainCamera = store.bool(forKey: "plainCamera")
        onboardingDone = store.bool(forKey: "onboardingDone")
        if let span = store.object(forKey: "referenceSpan") as? Double { tracker.estimator.referenceSpan = Float(span) }
        tiltAvailable = tilt.isAvailable
        tracker.trackedEye = trackedEye
        tracker.smoothing = Float(smoothing)
        UIDevice.current.isBatteryMonitoringEnabled = true
        NotificationCenter.default.addObserver(forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.applyAwake()
        }

        tracker.onSample = { [weak self] sample in
            guard let self else { return }
            self.rig.feed(sample)
            let seen = sample != nil
            if seen { self.lastActivity = Date() }
            if seen != self.faceVisible {
                self.faceVisible = seen
                self.stage.setFaceVisible(seen)
                self.refreshPace()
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
            // On a bougé l'appareil : quelqu'un est là.
            self?.touched()
        }
        if let saved = store.array(forKey: "rest") as? [Double], saved.count == 2 { rest = Vec2(Float(saved[0]), Float(saved[1])) }
        connectModules()
        if !motes { stage.setMotes(false) }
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
        // Tant qu'on parle avec l'assistant, la pièce reste éveillée.
        assistant.onPhase = { [weak self] _ in self?.touched() }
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
        refreshPace()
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
        rig.setBloom(entry.id == "neon")
    }

    // MARK: La vie de l'app

    func setActive(_ on: Bool) {
        active = on
        if on { tilt.start() } else { tilt.stop() }
        living.setActive(on)
        night.setActive(on)
        if on { tick() }
        lastActivity = Date()
        applyTracking()
        applyAwake()
        refreshPace()
    }

    private func applyAwake() {
        // Dans le simulateur, l'état de la batterie est inconnu : on fait comme si l'appareil était branché.
        let state = UIDevice.current.batteryState
        charging = state != .unplugged
        UIApplication.shared.isIdleTimerDisabled = active && keepAwake && (charging || !awakeOnlyCharging)
    }

    // MARK: Le rythme

    /// Quelqu'un vient de toucher l'écran ou de bouger l'appareil.
    func touched() {
        lastActivity = Date()
        refreshPace()
    }

    /// Le suivi est allumé mais personne n'est en vue depuis un moment : inutile de redessiner 120 fois par seconde.
    private var nobodyThere: Bool {
        guard trackingEnabled, tracker.isRunning, !faceVisible, onboardingDone, panel == nil, !arranger.active,
              timer.ringing == nil, assistant.phase == .idle else { return false }
        return Date().timeIntervalSince(lastActivity) > 20
    }

    /// Règle le rythme du dessin et celui du suivi : plein régime quand quelqu'un regarde ; une image par seconde et
    /// un coup d'œil de la caméra de temps en temps quand il n'y a personne ; rien du tout quand la pièce n'est pas
    /// à l'écran (iPhone Duo fermé, app en arrière-plan).
    private func refreshPace() {
        let resting = nobodyThere
        let rate = (!active || posture == .cover) ? 0 : (resting ? 1 : 120)
        if rate != frameRate { frameRate = rate }
        if tracker.idle != resting { tracker.idle = resting }
    }

    private func applyTracking() {
        tracker.prefersCamera = plainCamera
        if active, trackingEnabled, onboardingDone, !cameraDenied, posture != .cover {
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
        } else if posture == .stand {
            // Sans charnière lisible : l'angle réglé à la main (90° au départ).
            let hinge = hingeAngle.map { $0 + foldTrim } ?? manualHinge
            // La moitié basse est couchée sur le bureau : c'est la charnière qui donne l'angle de la moitié relevée.
            // `foldTrim` corrige la mesure si les lignes se cassent à la pliure.
            let fromHinge = Float((180 - min(150, max(40, hinge))) * .pi / 180)
            // Le capteur d'inclinaison est-il à plat ? Alors c'est l'autre moitié qu'on regarde, et la caméra voit
            // le plafond.
            if let measured, abs(measured.elevation - fromHinge) >= 25 * .pi / 180, measured.elevation < 20 * .pi / 180 {
                onDeck = true
            }
            // Le bureau est le sol de la pièce, la pliure son horizon : les deux moitiés sont décrites dans le même
            // repère, sans dévers, et la pièce passe de l'une à l'autre sans se casser.
            inputs.pose = ScreenPose(elevation: fromHinge)
            inputs.deck = height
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
        inputs.rest = rest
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
        lines.append((posture == .stand ? "deux moitiés" : "une vitre") + " / pliure \(foldMode.rawValue) / \(frameRate) images/s")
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

    /// Calibrer d'un geste : l'utilisateur regarde l'écran bien en face, à sa distance habituelle. Sa position devient
    /// le zéro : centrée de gauche à droite, et c'est là que la vue revient quand le visage n'est plus suivi.
    func calibrate() -> Bool {
        guard let (eye, window) = rig.measuredEye() else { return false }
        let offset = eye - window.center
        let distance = simd_dot(offset, window.normal)
        guard distance > 0.2 else { return false }
        centerX = Double(max(-20, min(20, -simd_dot(offset, window.right) * 100)))
        centerY = 0
        rest = Vec2(max(-0.3, min(0.4, simd_dot(offset, window.up))), min(0.9, distance))
        return true
    }

    var calibrated: Bool { rest != nil || centerX != 0 || centerY != 0 }

    func resetCenter() {
        centerX = 0
        centerY = 0
        rest = nil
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
    /// `-hinge 110` simule la charnière (`-stand YES` : en deux moitiés, même sur un écran large) ; `-skipIntro YES` passe l'accueil ; `-decor zen` et `-clock flip` choisissent le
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
        if store.bool(forKey: "stand") { Posture.forcedStand = true }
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
        if store.bool(forKey: "sweep") {
            startSweep()
            filming = true
        }
        // Les modules, pour les captures : chacun se montre dans un état imposé, sans achat ni autorisation.
        if store.bool(forKey: "aquarium") { aquarium.force(true) }
        if let state = store.string(forKey: "companion") { companion.force(true, state: state == "idle" ? nil : state) }
        if store.bool(forKey: "night") { night.force(true) }
        if store.bool(forKey: "models") { models.forceSample() }
        if let state = store.string(forKey: "assistant") { assistant.force(state) }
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

    // MARK: L'assistant

    /// Un doigt vient de se poser sur la pièce, à cet endroit de la vitre (`u`, `v` de 0 à 1 depuis le coin bas
    /// gauche ; `deck` : sur la moitié couchée de l'iPhone Duo). Sur le personnage, c'est lui parler.
    func tapped(u: Float, v: Float, deck: Bool) {
        guard onboardingDone, !arranger.active, companion.visible else { return }
        // Le personnage fait un quart d'unité de haut : on vise son milieu, avec un peu de marge pour le doigt.
        if stage.touches(CompanionDesk.key, under: u, v, deck: deck, height: 0.12, reach: 0.15) { assistant.poke() }
    }

    /// Une charnière simulée, pour le simulateur.
    @ObservationIgnored var debugHinge: Double?
}
