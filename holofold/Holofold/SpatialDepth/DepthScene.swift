import SceneKit
import UIKit
import simd

// MARK: - La scène de test

/// Une scène faite pour juger le relief : des formes simples à des profondeurs connues, de 4 cm devant l'écran
/// jusqu'au fond de la pièce. Elle ne tourne pas : chaque objet garde sa profondeur.
///
/// Derrière une vitre seule, l'origine des objets exposés est un quart de leur taille derrière l'écran : le plan
/// z = 0,25 de cette scène est donc exactement le plan de l'écran (tant que la convergence est à zéro).
enum DepthScene {
    static let id = "depth"
    /// Le plan de l'écran, dans le repère de la scène.
    static let screen: Float = 0.25

    static func build() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0x9AD8FF)
        e.still = true
        e.reach = screen + 0.86
        let z0 = screen

        // Une piste au sol, graduée tous les demi-pas : la barre claire marque le plan de l'écran.
        part(SCNBox(width: 0.86, height: 0.006, length: 2.7, chamferRadius: 0), Mat.solid(0x161A22, rough: 0.5),
             at: SIMD3<Float>(0, 0.003, z0 - 0.5), in: e.node)
        for step in -4...1 {
            let onScreen = step == 0
            let bar = SCNBox(width: 0.86, height: 0.004, length: onScreen ? 0.012 : 0.006, chamferRadius: 0)
            part(bar, Mat.glow(UIColor(hex: onScreen ? 0xFFE9A8 : 0x4C6A8A), power: onScreen ? 1.6 : 0.9),
                 at: SIMD3<Float>(0, 0.008, z0 + Float(step) * 0.5), in: e.node).castsShadow = false
        }

        // Le plan de l'écran lui-même : un cadre fin, debout.
        let rim = Mat.glow(UIColor(hex: 0xFFE9A8), power: 1.1)
        let t: CGFloat = 0.007
        for x in [-0.43, 0.43] as [Float] {
            part(SCNBox(width: t, height: 0.92, length: t, chamferRadius: 0), rim, at: SIMD3<Float>(x, 0.47, z0), in: e.node).castsShadow = false
        }
        part(SCNBox(width: 0.86, height: t, length: t, chamferRadius: 0), rim, at: SIMD3<Float>(0, 0.93, z0), in: e.node).castsShadow = false

        // Un cube à cheval sur le plan de l'écran : une moitié devant, une moitié derrière.
        let cube = part(SCNBox(width: 0.26, height: 0.26, length: 0.26, chamferRadius: 0.012), Mat.solid(0xFF8A3D, rough: 0.35),
                        at: SIMD3<Float>(0, 0.42, z0), in: e.node)
        cube.eulerAngles = SCNVector3(0.35, 0.6, 0)

        // Devant l'écran : une sphère qui sort nettement, et un petit cube un peu moins avancé.
        let ball = SCNSphere(radius: 0.1)
        ball.segmentCount = 48
        part(ball, Mat.solid(0xFF4D6A, rough: 0.25), at: SIMD3<Float>(-0.22, 0.7, z0 + 0.76), in: e.node)
        let chip = part(SCNBox(width: 0.12, height: 0.12, length: 0.12, chamferRadius: 0.006), Mat.solid(0xFFD23D, rough: 0.4),
                        at: SIMD3<Float>(0.25, 0.2, z0 + 0.4), in: e.node)
        chip.eulerAngles = SCNVector3(0, 0.5, 0)

        // Derrière l'écran, de plus en plus loin et de plus en plus froid.
        let orb = SCNSphere(radius: 0.14)
        orb.segmentCount = 48
        part(orb, Mat.solid(0x35D0BA, rough: 0.3), at: SIMD3<Float>(0.26, 0.5, z0 - 0.7), in: e.node)
        let block = part(SCNBox(width: 0.22, height: 0.22, length: 0.22, chamferRadius: 0.01), Mat.solid(0x3D8BFF, rough: 0.4),
                         at: SIMD3<Float>(-0.27, 0.3, z0 - 1.2), in: e.node)
        block.eulerAngles = SCNVector3(0, 0.4, 0)
        let cone = SCNCone(topRadius: 0, bottomRadius: 0.13, height: 0.36)
        cone.radialSegmentCount = 48
        part(cone, Mat.solid(0x8A5CFF, rough: 0.35), at: SIMD3<Float>(0.08, 0.19, z0 - 1.75), in: e.node)

        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = UIColor(hex: 0xFFF6EC)
        let lampNode = SCNNode()
        lampNode.light = lamp
        lampNode.simdPosition = SIMD3<Float>(0.3, 1.1, z0 + 0.6)
        e.node.addChildNode(lampNode)
        e.animate = { [unowned e] _ in e.power(lamp, 260) }
        return e
    }
}
