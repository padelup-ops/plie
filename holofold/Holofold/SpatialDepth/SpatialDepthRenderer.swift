import Metal
import MetalKit
import SceneKit
import simd

// MARK: - Le rendu en deux images
//
// SceneKit reste le moteur 3D : c'est lui qui dessine la scène, ses matières, ses ombres et ses lumières. Pour
// donner une image à chaque œil, on lui fait dessiner la scène deux fois, depuis LeftEyeCamera puis depuis
// RightEyeCamera, dans deux images Metal séparées. Ces deux images sont ensuite remises à une sortie
// (`StereoOutput`), qui est seule à savoir comment les montrer.

/// Ce que reçoit le programme de sortie. Même disposition que la structure `StereoUniforms` de Stereo.metal :
/// quatre nombres de 4 octets, puis deux vecteurs de 16 octets.
struct StereoUniforms {
    var mode: Int32
    var option: Int32
    var shift: Float
    var unused: Float = 0
    var lens: SIMD4<Float>
    var view: SIMD4<Float>
}

/// Les deux images d'un écran (ou d'une moitié d'écran plié), encore séparées.
struct StereoImages {
    let left: MTLTexture
    let right: MTLTexture
    /// L'écran physique auquel elles sont destinées.
    let screen: ScreenRect
    /// La zone de l'écran qu'elles doivent occuper, en points d'image.
    let viewport: MTLViewport
}

/// Une sortie : ce qui reçoit les deux images et les montre. Celle de l'app les pose sur l'écran de l'iPhone
/// (côte à côte, anaglyphe, colonnes entrelacées). Une optique à venir, capable d'afficher deux images
/// indépendantes, n'aurait qu'à fournir la sienne : rien d'autre ne changerait.
protocol StereoOutput: AnyObject {
    /// La taille de chaque image à préparer pour une zone de `width` × `height` points d'image.
    func targetSize(width: Int, height: Int) -> (width: Int, height: Int)
    /// Montre les deux images dans la zone en cours.
    func present(_ images: StereoImages, frame: SpatialFrame, encoder: MTLRenderCommandEncoder)
}

/// La sortie sur l'écran de l'appareil.
final class ScreenStereoOutput: StereoOutput {
    var options = StereoOptions()
    private let pipeline: MTLRenderPipelineState

    init?(device: MTLDevice, format: MTLPixelFormat) {
        guard let library = device.makeDefaultLibrary(),
              let vertex = library.makeFunction(name: "stereo_vertex"),
              let fragment = library.makeFunction(name: "stereo_fragment") else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = format
        guard let state = try? device.makeRenderPipelineState(descriptor: descriptor) else { return nil }
        pipeline = state
    }

    func targetSize(width: Int, height: Int) -> (width: Int, height: Int) {
        // Côte à côte, chaque image n'occupe que la moitié de la largeur : inutile de la dessiner plus grande.
        options.mode == .sideBySide ? (max(1, width / 2), height) : (width, height)
    }

    func present(_ images: StereoImages, frame: SpatialFrame, encoder: MTLRenderCommandEncoder) {
        let screen = images.screen
        let eye = screen.local(frame.stereo.center)
        // L'écart entre les images n'a de sens qu'avec deux vraies fenêtres ; une image comprimée pour un
        // téléviseur doit remplir exactement sa moitié.
        let shift: Float = options.mode == .sideBySide && options.sbsFormat == 0 ? options.sbsSeparation / 2 / max(0.001, screen.width) : 0
        var uniforms = StereoUniforms(
            mode: Int32(options.mode.rawValue),
            option: Int32(options.anaglyph),
            shift: shift,
            lens: SIMD4<Float>(options.lensPitch, options.lensGap, options.lensPhase, Float(images.viewport.width) / max(0.001, screen.width)),
            view: SIMD4<Float>(Float(images.viewport.originX), Float(images.viewport.originY), eye.x + screen.width / 2, eye.z))
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentTexture(options.swapEyes ? images.right : images.left, index: 0)
        encoder.setFragmentTexture(options.swapEyes ? images.left : images.right, index: 1)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<StereoUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }
}

final class SpatialDepthRenderer: NSObject, MTKViewDelegate {
    static let format = MTLPixelFormat.bgra8Unorm_srgb

    let device: MTLDevice
    /// La sortie en service. Remplaçable : c'est par là qu'une optique externe recevrait les deux images.
    var output: StereoOutput
    /// L'écran est plié en deux : le mur en haut, le sol en bas, chacun avec ses deux images. C'est la fraction
    /// de la hauteur où passe le pli, comptée depuis le haut ; `nil` : un seul écran.
    var split: CGFloat?
    /// La part de la résolution gardée (moins de 1 quand l'appareil chauffe).
    var scale: Float = 1
    var options = StereoOptions() {
        didSet { screenOutput.options = options }
    }

    private let engine: SpatialDepthEngine
    private let queue: MTLCommandQueue
    /// SceneKit ne laisse qu'un petit nombre de rendus en attente par moteur de rendu (voir
    /// `FoldAwareRenderer.rendersPerBuffer`). Chaque écran a donc le sien : le mur (ou l'écran entier) d'un côté,
    /// le sol de l'autre. Celui du sol n'existe que tant que l'écran est plié.
    private let sceneRenderer: SCNRenderer
    private var floorRenderer: SCNRenderer?
    private let screenOutput: ScreenStereoOutput

    /// Une image par œil et par écran, avec sa profondeur. Créées une fois, puis réutilisées tant que la taille
    /// ne change pas : dessiner ne réserve pas de mémoire.
    private struct Target {
        let color: MTLTexture
        let pass: MTLRenderPassDescriptor
        let width: Int
        let height: Int
    }
    private var targets: [Target?] = [nil, nil, nil, nil]

    init?(engine: SpatialDepthEngine) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let output = ScreenStereoOutput(device: device, format: SpatialDepthRenderer.format) else { return nil }
        self.device = device
        self.queue = queue
        self.engine = engine
        screenOutput = output
        self.output = output
        sceneRenderer = SpatialDepthRenderer.makeRenderer(device: device, engine: engine)
        super.init()
    }

    private static func makeRenderer(device: MTLDevice, engine: SpatialDepthEngine) -> SCNRenderer {
        let offscreen = SCNRenderer(device: device, options: nil)
        offscreen.scene = engine.scene
        offscreen.delegate = engine
        return offscreen
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    private func target(_ slot: Int, width: Int, height: Int) -> Target? {
        if let ready = targets[slot], ready.width == width, ready.height == height { return ready }
        let colorDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: SpatialDepthRenderer.format, width: width, height: height, mipmapped: false)
        colorDescriptor.usage = [.renderTarget, .shaderRead]
        colorDescriptor.storageMode = .private
        let depthDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: width, height: height, mipmapped: false)
        depthDescriptor.usage = .renderTarget
        depthDescriptor.storageMode = .private
        guard let color = device.makeTexture(descriptor: colorDescriptor),
              let depth = device.makeTexture(descriptor: depthDescriptor) else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = color
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .dontCare
        let made = Target(color: color, pass: pass, width: width, height: height)
        targets[slot] = made
        return made
    }

    func draw(in view: MTKView) {
        let begin = CACurrentMediaTime()
        let size = view.drawableSize
        guard size.width >= 8, size.height >= 8,
              let buffer = queue.makeCommandBuffer(),
              let screenPass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable else { return }

        // 1. Les yeux et les caméras de cette image. Les nœuds des caméras sont placés ici, puis SceneKit est
        // mis au courant tout de suite.
        let frame = engine.prepare(at: begin)
        SCNTransaction.flush()

        // 2. La scène, une fois par œil et par écran, chaque fois dans sa propre image.
        // Le pli coupe la surface là où le système le situe, pas forcément au milieu.
        let zones = FoldAwareRenderer.viewports(size: size, split: frame.floorScreen != nil ? split : nil)
        let folded = zones.lower != nil
        let full = Double(size.height), top = Double(zones.upper.height)
        let wide = Double(size.width)
        let k = Double(max(0.5, min(1, scale)))
        let wall = output.targetSize(width: Int(wide * k), height: Int(top * k))
        guard let leftWall = target(0, width: max(4, wall.width), height: max(4, wall.height)),
              let rightWall = target(1, width: max(4, wall.width), height: max(4, wall.height)) else { return }
        draw(engine.leftWallCamera, with: sceneRenderer, into: leftWall, buffer: buffer, at: begin)
        draw(engine.rightWallCamera, with: sceneRenderer, into: rightWall, buffer: buffer, at: begin)
        var leftFloor: Target?, rightFloor: Target?
        if folded {
            // Les deux images du sol passent par leur propre moteur de rendu : quatre rendus d'un même moteur
            // dans un tampon pas encore envoyé bloqueraient le fil principal pour de bon.
            let second = floorRenderer ?? SpatialDepthRenderer.makeRenderer(device: device, engine: engine)
            floorRenderer = second
            let floor = output.targetSize(width: Int(wide * k), height: Int((full - top) * k))
            leftFloor = target(2, width: max(4, floor.width), height: max(4, floor.height))
            rightFloor = target(3, width: max(4, floor.width), height: max(4, floor.height))
            if let leftFloor { draw(engine.leftFloorCamera, with: second, into: leftFloor, buffer: buffer, at: begin) }
            if let rightFloor { draw(engine.rightFloorCamera, with: second, into: rightFloor, buffer: buffer, at: begin) }
        } else if floorRenderer != nil {
            // Écran déplié : les images du sol et leur moteur de rendu sont rendus au système.
            floorRenderer = nil
            targets[2] = nil
            targets[3] = nil
        }

        // 3. La sortie : c'est seulement ici que les deux images se rejoignent, si le mode le demande.
        screenPass.colorAttachments[0].loadAction = .clear
        screenPass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: screenPass) else { return }
        let upper = MTLViewport(originX: 0, originY: 0, width: wide, height: top, znear: 0, zfar: 1)
        encoder.setViewport(upper)
        output.present(StereoImages(left: leftWall.color, right: rightWall.color, screen: frame.wallScreen, viewport: upper),
                       frame: frame, encoder: encoder)
        if folded, let leftFloor, let rightFloor, let floorScreen = frame.floorScreen {
            let lower = MTLViewport(originX: 0, originY: top, width: wide, height: full - top, znear: 0, zfar: 1)
            encoder.setViewport(lower)
            output.present(StereoImages(left: leftFloor.color, right: rightFloor.color, screen: floorScreen, viewport: lower),
                           frame: frame, encoder: encoder)
        }
        encoder.endEncoding()

        let monitor = engine.monitor
        buffer.addCompletedHandler { done in
            monitor.gpu(done.gpuEndTime - done.gpuStartTime)
        }
        buffer.present(drawable)
        buffer.commit()
        monitor.frame(at: begin, encode: CACurrentMediaTime() - begin)
    }

    private func draw(_ camera: SCNNode, with renderer: SCNRenderer, into target: Target, buffer: MTLCommandBuffer, at time: TimeInterval) {
        renderer.pointOfView = camera
        renderer.render(atTime: time, viewport: CGRect(x: 0, y: 0, width: target.width, height: target.height),
                        commandBuffer: buffer, passDescriptor: target.pass)
    }
}
