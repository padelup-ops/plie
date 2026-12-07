import Observation
import Projection
import SceneKit
import simd

/// La scène vue depuis le fil principal : c'est par elle que les modules de l'app (horloge, photos, concentration…)
/// posent leurs objets dans la pièce et les modifient. Elle fait passer chaque changement sur le fil du rendu.
///
/// La règle : un objet de la pièce (`RoomFeature`) se construit où l'on veut, mais une fois confié à la scène, on ne le
/// touche plus que dans `change(_:_:)`.
final class RoomStage {
    let rig: WindowRig
    let room = RoomScene()
    let light = LightDirector()

    /// Les places choisies par l'utilisateur, par nom d'objet. Gardées d'un lancement à l'autre.
    private var placements: [String: Placement] = [:]
    /// La place que les décors prévoient pour chaque objet présent.
    private var slots: [String: Slot] = [:]

    init(rig: WindowRig) {
        self.rig = rig
        if let data = UserDefaults.standard.data(forKey: "placements"),
           let saved = try? JSONDecoder().decode([String: Placement].self, from: data) {
            placements = saved
        }
        rig.show(room)
        light.onChange = { [weak self] new, instantly in
            guard let self else { return }
            self.rig.perform { [room = self.room] in room.setLight(new, instantly: instantly) }
        }
        light.push(instantly: true)
    }

    /// Change le décor. `make` est appelé sur le fil du rendu.
    func setDecor(_ make: @escaping () -> Decor) {
        rig.perform { [room] in room.setDecor(make()) }
    }

    /// Pose, remplace ou retire (`nil`) l'objet rangé sous ce nom. Un objet déplaçable (`Placeable`) retrouve la place
    /// que l'utilisateur lui avait donnée.
    func set(_ feature: RoomFeature?, key: String) {
        if let placeable = feature as? Placeable {
            slots[key] = placeable.slot
            placeable.placement = placements[key]
        } else {
            slots[key] = nil
        }
        // L'objet vient d'être construit sur ce fil : ses réglages de départ sont appliqués tout de suite, pour ne pas
        // arriver après ceux que le fil du rendu lui donnera à sa première image.
        SCNTransaction.flush()
        rig.perform { [room] in room.setFeature(feature, key: key) }
    }

    /// Modifie un objet déjà dans la pièce : `stage.change(clock) { $0.options = new }`.
    func change<F: AnyObject>(_ feature: F, _ body: @escaping (F) -> Void) {
        rig.perform { body(feature) }
    }

    /// Déplace un objet (`Placeable`) et s'en souvient. `nil` : retour à la place prévue par le décor.
    func place(_ key: String, at placement: Placement?) {
        placements[key] = placement
        if let data = try? JSONEncoder().encode(placements) { UserDefaults.standard.set(data, forKey: "placements") }
        rig.perform { [room] in room.place(key, at: placement) }
    }

    /// Où est cet objet en ce moment : la place choisie par l'utilisateur, sinon celle du décor.
    func placement(of key: String) -> Placement? {
        if let chosen = placements[key] { return chosen }
        guard let slot = slots[key], let anchors else { return nil }
        return anchors.spot(slot)
    }

    /// L'utilisateur a-t-il déplacé cet objet ?
    func isMoved(_ key: String) -> Bool { placements[key] != nil }

    /// Oublie la place d'un objet qui n'existe plus (une photo retirée, par exemple).
    func forget(_ key: String) {
        guard placements[key] != nil else { return }
        placements[key] = nil
        if let data = try? JSONEncoder().encode(placements) { UserDefaults.standard.set(data, forKey: "placements") }
    }

    /// Un visage est-il suivi ? Le personnage s'en sert.
    func setFaceVisible(_ visible: Bool) {
        rig.perform { [room] in room.faceVisible = visible }
    }

    /// Montre ou cache les poussières qui flottent dans la pièce.
    func setMotes(_ shown: Bool) {
        rig.perform { [room] in room.showsMotes = shown }
    }

    /// La forme de la pièce et les places du décor (`nil` tant que rien n'a été affiché).
    var anchors: RoomAnchors? { room.currentAnchors }

    /// Le point d'une surface de la pièce qu'on voit sous ce point de l'écran. `u`, `v` : de 0 à 1 sur la fenêtre,
    /// depuis son coin bas gauche. Sert à faire glisser un objet au doigt. `deck` : le doigt est sur la moitié couchée
    /// de l'iPhone Duo plié, l'autre pan de la vitre.
    func point(under u: Float, _ v: Float, on surface: Placement.Surface, deck: Bool = false) -> Vec3? {
        guard let anchors else { return nil }
        let (eye, raised) = rig.viewpoint()
        var window = raised
        if deck {
            guard let lower = anchors.layout.deck else { return nil }
            window = lower
        }
        let through = window.point(u: u, v: v)
        let (origin, normal) = anchors.plane(surface)
        let direction = through - eye
        let slope = simd_dot(direction, normal)
        guard abs(slope) > 1e-6 else { return nil }
        let t = simd_dot(origin - eye, normal) / slope
        guard t > 0 else { return nil }
        return eye + direction * t
    }

    /// Le rayon qui part de l'œil et passe par ce point de l'écran (`u`, `v` : de 0 à 1 sur la fenêtre, depuis son coin
    /// bas gauche). Sert à savoir quel objet est sous le doigt.
    func ray(under u: Float, _ v: Float, deck: Bool = false) -> (origin: Vec3, direction: Vec3)? {
        guard let anchors else { return nil }
        let (eye, raised) = rig.viewpoint()
        var window = raised
        if deck {
            guard let lower = anchors.layout.deck else { return nil }
            window = lower
        }
        let direction: Vec3 = window.point(u: u, v: v) - eye
        let length: Float = simd_length(direction)
        guard length > 1e-6 else { return nil }
        return (eye, direction / length)
    }

    /// Le doigt est-il sur cet objet ? Le rayon qui passe sous le doigt frôle-t-il son milieu : `height` au-dessus de sa
    /// place, à moins de `reach` (les deux dans le repère de l'objet) ? `u`, `v`, `deck` : comme pour `ray(under:)`.
    func touches(_ key: String, under u: Float, _ v: Float, deck: Bool = false, height: Float, reach: Float) -> Bool {
        guard let anchors, let place = placement(of: key), let aim = ray(under: u, v, deck: deck) else { return false }
        let pose: simd_float4x4 = anchors.transform(place)
        let up: SIMD4<Float> = pose.columns.1
        let size: Float = simd_length(Vec3(up.x, up.y, up.z))
        let middle: SIMD4<Float> = pose * SIMD4<Float>(0, height, 0, 1)
        let toMiddle: Vec3 = Vec3(middle.x, middle.y, middle.z) - aim.origin
        let along: Float = simd_dot(toMiddle, aim.direction)
        guard along > 0 else { return false }
        let miss: Float = simd_length(toMiddle - aim.direction * along)
        return miss <= reach * size
    }
}

/// La lumière de la pièce, décidée à plusieurs : le décor donne l'ambiance, l'utilisateur la règle, puis l'heure du
/// jour, les pauses du mode concentration, le mode nuit et le réveil en douceur la modulent, dans cet ordre.
@Observable
final class LightDirector {
    @ObservationIgnored var onChange: ((RoomLight, Bool) -> Void)?
    @ObservationIgnored private let store = UserDefaults.standard

    /// L'ambiance du décor du moment.
    var mood = RoomLight() { didSet { push() } }

    // Les réglages de l'utilisateur
    /// L'intensité : 1 = celle du décor.
    var intensity: Double { didSet { store.set(intensity, forKey: "light.intensity"); push() } }
    /// D'où vient la lumière, en degrés (négatif : de la gauche). `nil` : comme le décor l'a prévu.
    var direction: Double? { didSet { store.set(direction, forKey: "light.direction"); push() } }
    /// Plus froide (négatif) ou plus chaude (positif) que le décor, de −0,5 à 0,5.
    var warmth: Double { didSet { store.set(warmth, forKey: "light.warmth"); push() } }

    // Ce que les modules demandent
    /// La lumière du jour d'après l'heure réelle (pièce vivante). `nil` : pas de cycle du jour.
    var daylight: Daylight? { didSet { if oldValue != daylight { push() } } }
    /// Une pause du mode concentration : lumière plus basse et plus chaude.
    var focusBreak = false { didSet { if oldValue != focusBreak { push() } } }
    /// Le mode nuit : lumière rouge très douce.
    var night = false { didSet { if oldValue != night { push() } } }
    /// Le réveil en douceur : de 0 (nuit) à 1 (plein jour). `nil` : pas de réveil en cours.
    var wake: Float? { didSet { if oldValue != wake { push() } } }

    struct Daylight: Equatable {
        /// De 0 (nuit noire) à 1 (plein jour).
        var level: Float
        /// La couleur du moment : chaude au lever et au coucher, froide la nuit.
        var warmth: Float
    }

    init() {
        intensity = store.object(forKey: "light.intensity") as? Double ?? 1
        direction = store.object(forKey: "light.direction") as? Double
        warmth = store.object(forKey: "light.warmth") as? Double ?? 0
    }

    /// La lumière qui résulte de tout cela.
    var resolved: RoomLight {
        var l = mood
        if let daylight {
            l.brightness *= 0.35 + 0.65 * daylight.level
            l.warmth += (daylight.warmth - l.warmth) * 0.5
        }
        l.brightness *= Float(intensity)
        l.warmth = max(0, min(1, l.warmth + Float(warmth)))
        if let direction { l.azimuth = Float(direction) * .pi / 180 }
        if focusBreak {
            l.brightness *= 0.62
            l.warmth = min(1, l.warmth + 0.3)
        }
        if night {
            l.brightness = min(l.brightness, 0.3)
            l.tint = SIMD3<Float>(1, 0.2, 0.12)
        }
        if let wake {
            let k = max(0, min(1, wake))
            let morning = RoomLight(brightness: 1.15, warmth: 0.85, azimuth: l.azimuth, height: l.height, tint: nil)
            let from = l.rgb, to = morning.rgb
            l.brightness += (morning.brightness - l.brightness) * k
            l.warmth += (morning.warmth - l.warmth) * k
            l.tint = k >= 0.999 ? nil : from + (to - from) * k
        }
        return l
    }

    func push(instantly: Bool = false) {
        onChange?(resolved, instantly)
    }
}
