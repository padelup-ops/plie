import CoreMotion
import Foundation
import Projection
import simd

/// L'inclinaison de l'appareil : la gravité mesurée par CoreMotion, dans le repère de l'appareil.
/// Elle dit à quel angle l'écran est posé par rapport au bureau, en arrière comme sur le côté.
final class TiltSensor {
    /// Appelé sur le fil principal quand l'inclinaison a changé de façon visible (gravité corrigée et lissée).
    var onGravity: ((Vec3) -> Void)?

    /// Le zéro réglé par « Calibrer ».
    var calibration: TiltCalibration? {
        didSet {
            if let g = calibration?.reference {
                UserDefaults.standard.set([Double(g.x), Double(g.y), Double(g.z)], forKey: TiltSensor.key)
            } else {
                UserDefaults.standard.removeObject(forKey: TiltSensor.key)
            }
            published = nil
        }
    }

    var isAvailable: Bool { motion.isDeviceMotionAvailable }

    private static let key = "tiltReference"
    private let motion = CMMotionManager()
    /// La dernière mesure brute, sans correction.
    private var raw: Vec3?
    private var smooth: Vec3?
    private var published: Vec3?

    init() {
        if let saved = UserDefaults.standard.array(forKey: TiltSensor.key) as? [Double], saved.count == 3 {
            calibration = TiltCalibration(flatGravity: Vec3(Float(saved[0]), Float(saved[1]), Float(saved[2])))
        }
    }

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 30
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let g = data?.gravity else { return }
            self.feed(Vec3(Float(g.x), Float(g.y), Float(g.z)))
        }
    }

    func stop() {
        if motion.isDeviceMotionActive { motion.stopDeviceMotionUpdates() }
        smooth = nil
        published = nil
    }

    /// L'appareil est posé à plat, écran vers le haut : cette mesure devient le zéro. Rend faux s'il n'est pas à plat.
    func calibrateFlat() -> Bool {
        guard let raw, let new = TiltCalibration(flatGravity: raw) else { return false }
        calibration = new
        return true
    }

    private func feed(_ g: Vec3) {
        raw = g
        let fixed = calibration?.corrected(g) ?? g
        // L'appareil est posé : on lisse fort, pour que la pièce ne tremble pas quand on touche le bureau.
        var s = smooth ?? fixed
        s += (fixed - s) * 0.18
        smooth = s
        // On ne redessine la pièce que si l'angle a bougé d'au moins un sixième de degré.
        if let last = published, simd_length(s - last) < 0.003 { return }
        published = s
        onGravity?(s)
    }
}
