import AVFoundation

// Le son de l'appli : un moteur audio et une seule source, qui demande ses échantillons à SynthCore.
// Tout s'appelle depuis le fil principal. Si le moteur ne peut pas démarrer, l'appli continue en silence.

final class Sound {
    static let shared = Sound()

    /// L'interrupteur « Son ». Coupé, rien ne s'entend et un film n'enregistre que du silence.
    var muted = false { didSet { core.muted = muted } }

    /// Le même interrupteur, vu de l'autre côté.
    var enabled: Bool {
        get { !muted }
        set { muted = !newValue }
    }

    /// Faux sur l'accueil : plus aucun son, sans toucher au réglage.
    var active = true {
        didSet {
            core.active = active
            // Rien ne doit rester allumé, ni crépiter, d'une séance à la suivante.
            if !active { core.input = SynthInput() }
        }
    }

    /// Le son tel qu'il sort, pour l'écrire dans un film. Appelé sur un fil audio, pas sur le fil principal,
    /// et seulement tant que le moteur tourne.
    var onBuffer: ((AVAudioPCMBuffer, AVAudioTime) -> Void)? { didSet { tap() } }

    /// Le format des tampons donnés à `onBuffer` : toujours 48 kHz sur deux canaux, quelle que soit la sortie.
    /// Rien tant que le moteur ne tourne pas.
    var format: AVAudioFormat? { wired && engine.isRunning ? fixed : nil }

    private let core = SynthCore(sampleRate: 48_000)
    private let fixed = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)
    private var engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    /// Entre la source et le mélangeur principal : sa sortie garde notre format même quand la sortie matérielle
    /// en change, et c'est là qu'un film vient écouter.
    private var bus: AVAudioMixerNode?
    private var wired = false
    private var tapped = false
    private var wanted = false
    private var paused = false
    private var observers: [NSObjectProtocol] = []

    private init() {}

    // MARK: - Marche et arrêt

    /// Au premier geste de l'utilisateur. Sans effet si le son tourne déjà.
    func start() {
        wanted = true
        observe()
        run()
    }

    func stop() {
        wanted = false
        engine.stop()
    }

    /// L'appli passe à l'arrière-plan.
    func pause() {
        paused = true
        engine.pause()
    }

    /// L'appli revient. Ne relance rien si `start()` n'a jamais été appelé.
    func resume() {
        paused = false
        run()
    }

    // MARK: - Ce que le moteur de gestes fait entendre

    /// À chaque image : l'état des techniques, pour les voix continues.
    func sync(_ st: Engine) {
        guard wanted, st.slots.count >= 2 else { return }
        let w = st.wave, a = st.slots[0], b = st.slots[1], d = st.domain
        var i = SynthInput()
        i.wavePhase = w.phase == "charge" ? .charge : w.phase == "fire" ? .fire : .idle
        i.waveCharge = w.charge
        i.waveDecided = w.decided
        i.waveEnv = w.env
        i.orbA = a.orb; i.orbB = b.orb
        i.shots = !st.shots.isEmpty
        i.rayA = a.ray; i.rayB = b.ray
        i.bladeA = a.blade; i.bladeB = b.blade
        i.fistA = a.fist; i.fistB = b.fist
        i.aura = st.aura.level
        i.sunIdle = st.sun.phase == "idle"
        i.sun = st.sun.level
        i.breath = st.breath.level
        i.shield = st.shield.level
        i.wings = st.wings.level
        i.domainPhase = d.phase == "on" ? .on : d.phase == "charge" ? .charge : .idle
        i.domainLevel = d.level
        i.domainCharge = d.charge
        core.input = i
    }

    /// Le son d'un événement.
    func event(_ ev: GestureEvent) {
        // Moteur à l'arrêt, les coups s'empileraient pour éclater tous ensemble au redémarrage.
        guard wanted, engine.isRunning else { return }
        core.trigger(ev.type, fusion: ev.fusion)
    }

    // MARK: - Le moteur audio

    private func run() {
        guard wanted, !paused, !engine.isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        // .ambient : le bouton silence du téléphone est respecté et la musique des autres applis continue.
        try? session.setCategory(.ambient, mode: .default, options: [])
        try? session.setActive(true)
        guard wire() else { return }
        engine.prepare()
        do { try engine.start() } catch { return }
        tap()
    }

    /// Branche la source sur la sortie. Faux quand il n'y a pas de sortie utilisable.
    private func wire() -> Bool {
        guard let fixed = fixed else { return false }
        // Brancher sur une sortie sans format lève une exception qu'on ne peut pas rattraper : on vérifie avant.
        let out = engine.outputNode.outputFormat(forBus: 0)
        guard out.sampleRate > 0, out.channelCount > 0 else { return false }
        if wired { return true }
        let source = self.source ?? Sound.makeSource(core, fixed)
        let bus = self.bus ?? AVAudioMixerNode()
        if self.source == nil { engine.attach(source); self.source = source }
        if self.bus == nil { engine.attach(bus); self.bus = bus }
        engine.connect(source, to: bus, format: fixed)
        engine.connect(bus, to: engine.mainMixerNode, format: fixed)
        wired = true
        return true
    }

    /// Hors de l'instance et sans rien capturer d'elle : ce bloc tourne sur le fil audio.
    private static func makeSource(_ core: SynthCore, _ format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { silence, _, frameCount, list -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            guard let first = buffers.first, let data = first.mData else { return noErr }
            let frames = min(Int(frameCount), Int(first.mDataByteSize) / MemoryLayout<Float>.size)
            let quiet = core.render(into: data.assumingMemoryBound(to: Float.self), frames: frames)
            // Le même signal sur chaque canal : ainsi aucune loi de panoramique ne change le niveau en route.
            for k in 1..<buffers.count {
                if let other = buffers[k].mData {
                    let bytes = min(frames * MemoryLayout<Float>.size, Int(buffers[k].mDataByteSize))
                    other.copyMemory(from: data, byteCount: bytes)
                }
            }
            silence.pointee = ObjCBool(quiet)
            return noErr
        }
    }

    /// Pose ou retire l'écoute du film.
    private func tap() {
        guard let bus = bus else { return }
        if tapped { bus.removeTap(onBus: 0); tapped = false }
        guard wired, let handler = onBuffer else { return }
        bus.installTap(onBus: 0, bufferSize: 2048, format: nil) { buffer, when in handler(buffer, when) }
        tapped = true
    }

    // MARK: - Ce qui arrête le moteur sans nous prévenir

    private func observe() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        // L'annonce arrive sur n'importe quel fil, parfois celui du moteur audio qui attend qu'on ait fini :
        // on y répond après coup, sur le fil principal.
        func on(_ name: Notification.Name, _ act: @escaping (Sound, UInt?) -> Void) {
            observers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
                let kind = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                DispatchQueue.main.async { [weak self] in
                    if let self = self { act(self, kind) }
                }
            })
        }
        // Un appel, une alarme : le système coupe le son, puis nous le rend.
        on(AVAudioSession.interruptionNotification) { sound, kind in
            if kind == AVAudioSession.InterruptionType.began.rawValue {
                // Pour que le moteur se sache arrêté et reparte à la fin de l'interruption.
                sound.engine.pause()
            } else {
                sound.run()
            }
        }
        // Un casque branché ou débranché : le moteur s'arrête de lui-même et attend d'être relancé.
        on(.AVAudioEngineConfigurationChange) { sound, _ in
            if !sound.engine.isRunning { sound.wired = false }
            sound.run()
        }
        on(AVAudioSession.routeChangeNotification) { sound, _ in sound.run() }
        // Le service audio du système a redémarré : le moteur ne vaut plus rien, il en faut un neuf.
        on(AVAudioSession.mediaServicesWereResetNotification) { sound, _ in sound.rebuild() }
    }

    private func rebuild() {
        engine = AVAudioEngine()
        source = nil
        bus = nil
        wired = false
        tapped = false
        run()
    }
}
