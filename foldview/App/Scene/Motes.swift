import Projection
import SceneKit
import UIKit
import simd

/// Les poussières : quelques grains de lumière qui dérivent lentement dans la pièce, chacun à sa profondeur.
///
/// Quand la tête bouge, les plus proches glissent devant les plus lointains : c'est l'indice de relief le plus direct
/// qui soit, bien plus parlant qu'un mur. Sur l'iPhone Duo plié, une partie flotte devant l'écran, au-dessus de la
/// moitié couchée, là où se tient l'horloge.
///
/// Tout se passe sur le fil du rendu, comme pour les objets de la pièce.
final class Motes {
    let node = SCNNode()

    private struct Mote {
        let node: SCNNode
        var home: Vec3
        let phase: Float
        let pace: Float
    }

    private var motes: [Mote] = []
    private let material = SCNMaterial()
    /// De combien un grain s'éloigne de sa place, en mètres.
    private var sway: Float = 0.005

    static let count: Int = 24

    init() {
        material.lightingModel = .constant
        material.diffuse.contents = UIColor(white: 0.6, alpha: 1)
        material.blendMode = .add
        material.writesToDepthBuffer = false
        let shape = SCNSphere(radius: 1)
        shape.segmentCount = 8
        shape.materials = [material]
        for i in 0..<Motes.count {
            let grain = SCNNode(geometry: shape)
            grain.castsShadow = false
            grain.renderingOrder = 20
            node.addChildNode(grain)
            let f = Float(i)
            motes.append(Mote(node: grain, home: Vec3(0, 0, 0), phase: f * 1.93, pace: 0.16 + 0.19 * Motes.noise(f * 3.1)))
        }
    }

    /// Un nombre entre 0 et 1, toujours le même pour la même entrée : les grains gardent leur place d'un lancement à l'autre.
    private static func noise(_ x: Float) -> Float {
        let v = sin(x * 12.9898 + 4.1) * 43758.547
        return v - v.rounded(.down)
    }

    func layout(_ anchors: RoomAnchors) {
        let b = anchors.box
        let u = anchors.unit
        guard b.width > 0.005, b.depth > 0.005, u > 0.005 else { return }
        sway = u * 0.07
        let window = anchors.layout.window
        // La largeur de l'écran, un peu débordée ; du sol au haut de l'écran ; du fond jusqu'à l'avant.
        let half: Float = simd_length(window.topRight - window.topLeft) * 0.56
        let top: Float = max(window.topLeft.y, b.floorY + u * 0.5)
        // Derrière une seule vitre, rien ne flotte devant elle : ses bords couperaient les grains.
        let nearZ: Float = anchors.folded ? b.frontZ * 0.75 : min(b.frontZ, anchors.layout.ceilingFrontZ) - b.depth * 0.06
        let farZ: Float = b.backZ + b.depth * 0.05
        for i in motes.indices {
            let f = Float(i)
            let x: Float = (Motes.noise(f * 1.7 + 0.3) * 2 - 1) * half
            let y: Float = b.floorY + u * 0.1 + (top - b.floorY - u * 0.1) * Motes.noise(f * 2.9 + 1.1)
            let z: Float = farZ + (nearZ - farZ) * Motes.noise(f * 4.3 + 2.2)
            motes[i].home = Vec3(window.center.x + x, y, z)
            let size: Float = u * (0.0045 + 0.005 * Motes.noise(f * 5.9 + 0.7))
            motes[i].node.simdScale = Vec3(repeating: size)
        }
    }

    func update(_ frame: RoomFrame) {
        for mote in motes {
            // L'angle se calcule en double précision : plus de saut des grains toutes les heures, et le mouvement
            // reste fluide même après des jours sans redémarrer l'appareil.
            let a: Double = frame.time * Double(mote.pace) + Double(mote.phase)
            let drift = Vec3(Float(sin(a)), Float(sin(a * 0.71 + 1.3)) * 0.7, Float(cos(a * 0.83 + 0.4)))
            mote.node.simdPosition = mote.home + drift * sway
        }
    }

    /// Les grains prennent la couleur de la lumière ; dans une pièce sombre, ils brillent un peu plus.
    func apply(_ light: RoomLight) {
        let dark: Float = max(0, min(1, 1.1 - light.brightness))
        let c = (light.rgb * 0.6 + SIMD3<Float>(repeating: 0.4)) * (0.42 + 0.3 * dark)
        material.diffuse.contents = UIColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
    }
}
