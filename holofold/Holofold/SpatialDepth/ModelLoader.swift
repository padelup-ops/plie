import SceneKit
import UniformTypeIdentifiers

// MARK: - Le modèle 3D du spectateur

/// Le modèle choisi par le spectateur : un fichier USDZ copié dans les documents de l'app, puis chargé par SceneKit
/// avec ses matières, sa hiérarchie et ses animations. Le moteur de relief ne touche jamais au modèle lui-même :
/// il ne déplace que le point de vue.
enum ModelLoader {
    /// Les formats acceptés à l'import.
    static let types: [UTType] = [.usdz]

    /// Où est rangé le modèle.
    static var url: URL {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return folder.appendingPathComponent("model.usdz")
    }

    static var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    /// Copie le fichier choisi dans les documents de l'app.
    static func importFile(from source: URL) -> Bool {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        try? FileManager.default.removeItem(at: url)
        do {
            try FileManager.default.copyItem(at: source, to: url)
        } catch {
            return false
        }
        return true
    }

    /// Le modèle, ramené aux conventions des objets exposés : 1 de haut, posé sur y = 0, centré, et tenant dans un
    /// cylindre de rayon 0,42. Seul le nœud qui le porte est mis à l'échelle : le modèle n'est pas modifié.
    static func load() -> SCNNode? {
        guard exists, let scene = try? SCNScene(url: url, options: nil) else { return nil }
        let holder = SCNNode()
        for child in Array(scene.rootNode.childNodes) { holder.addChildNode(child) }
        let (low, high) = holder.boundingBox
        let size = SIMD3<Float>(high.x - low.x, high.y - low.y, high.z - low.z)
        let fit = max(size.y, max(size.x, size.z) / 0.84)
        guard fit > 0, fit.isFinite else { return nil }
        let k = 1 / fit
        holder.scale = SCNVector3(k, k, k)
        holder.position = SCNVector3(-(low.x + high.x) / 2 * k, -low.y * k, -(low.z + high.z) / 2 * k)
        return holder
    }
}
