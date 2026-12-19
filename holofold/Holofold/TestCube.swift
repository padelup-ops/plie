import SceneKit
import UIKit
import simd

// MARK: - Le cube de test

/// De quoi vérifier d'un coup d'œil que la perspective est bien réglée :
/// - un cube en fil de lumière, vu de trois quarts : ses arêtes doivent rester droites et parallèles quand la tête
///   bouge, sans se casser sur le pli ;
/// - une tige dorée qui traverse le pli en biais : si elle se casse au pli, l'angle du pli est mal réglé ;
/// - une règle de 5 cm couchée devant le cube : posée contre une vraie règle, elle dit si la taille réelle de
///   l'écran est bien réglée. Sa longueur vient de la taille que l'app connaît à cet écran et de la correction
///   « Taille réelle » : elle ne mesure 5 cm que si ces deux-là sont justes.
///
/// Rien ne tourne : c'est un instrument. L'idée vient du projet libre Ghostlight (Nyllon LLC, licence MIT) ; le
/// dessin et le code sont ceux de Fold Holo.
enum TestCube {
    static let id = "cube"
    /// La longueur de la règle, en mètres.
    static let ruler: Float = 0.05

    /// La longueur de la règle dans le repère de l'objet, quand l'objet mesure `size` mètres de haut.
    static func rulerLength(size: Float) -> Float {
        size.isFinite && size > 0.0001 ? ruler / size : 0
    }

    static func exhibit() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0x6FE3FF)
        e.silent = true
        e.still = true
        let cyan = Mat.glow(UIColor(hex: 0x6FE3FF), power: 1.7)
        let white = Mat.glow(UIColor(hex: 0xF2F6FF), power: 1.5)
        let mint = Mat.glow(UIColor(hex: 0x7CFFC4), power: 1.6)
        let gold = Mat.glow(UIColor(hex: 0xFFD27A), power: 1.9)

        // Le cube : arêtes du bas cyan, du haut blanches, montants menthe. Tourné de trois quarts.
        let cube = SCNNode()
        cube.simdPosition = SIMD3<Float>(0, 0.3, 0)
        cube.eulerAngles = SCNVector3(0, 0.6, 0)
        e.node.addChildNode(cube)
        let t: CGFloat = 0.011, side: Float = 0.44, h = side / 2
        for a in [-h, h] {
            for b in [-h, h] {
                part(SCNBox(width: CGFloat(side), height: t, length: t, chamferRadius: 0), a < 0 ? cyan : white, at: SIMD3<Float>(0, a, b), in: cube)
                part(SCNBox(width: t, height: t, length: CGFloat(side), chamferRadius: 0), a < 0 ? cyan : white, at: SIMD3<Float>(b, a, 0), in: cube)
                part(SCNBox(width: t, height: CGFloat(side), length: t, chamferRadius: 0), mint, at: SIMD3<Float>(a, 0, b), in: cube)
            }
        }
        // Un petit cube plein au milieu : il cache ce qui est derrière lui, ce qui aide l'œil à lire la profondeur.
        part(SCNBox(width: 0.16, height: 0.16, length: 0.16, chamferRadius: 0.01), Mat.solid(0x2A3550, rough: 0.4, glow: 0x16223A), in: cube)

        // La tige : du haut du fond au bas de l'avant, elle traverse le pli.
        limb(from: SIMD3<Float>(-0.4, 0.96, -0.3), to: SIMD3<Float>(0.4, 0.06, 0.42), r0: 0.006, r1: 0.006, gold, in: e.node)

        // La règle : un trait de longueur 1, mis à la bonne longueur à chaque image, et ses graduations tous les
        // cinq millimètres (plus longues tous les centimètres).
        let ruler = SCNNode()
        ruler.name = "ruler"
        ruler.simdPosition = SIMD3<Float>(0, 0.004, 0.4)
        e.node.addChildNode(ruler)
        part(SCNBox(width: 1, height: 0.004, length: 0.006, chamferRadius: 0), gold, in: ruler)
        for i in 0...10 {
            let long = i % 2 == 0
            part(SCNBox(width: 0.012, height: 0.004, length: long ? 0.05 : 0.028, chamferRadius: 0), i == 0 || i == 10 ? white : gold,
                 at: SIMD3<Float>(-0.5 + Float(i) / 10, 0, long ? -0.025 : -0.014), in: ruler)
        }

        let lamp = SCNLight()
        lamp.type = .omni
        let lampNode = SCNNode()
        lampNode.light = lamp
        lampNode.simdPosition = SIMD3<Float>(0.3, 0.9, 0.5)
        e.node.addChildNode(lampNode)
        e.node.enumerateHierarchy { child, _ in child.castsShadow = false }

        e.animate = { [unowned e] _ in
            e.power(lamp, 260)
            // `gain` est la taille réelle de l'objet au carré : la règle garde ses 5 cm quelle que soit cette taille.
            let length = TestCube.rulerLength(size: e.gain.squareRoot())
            ruler.scale = SCNVector3(length, 1, 1)
            ruler.isHidden = length <= 0
        }
        return e
    }
}
