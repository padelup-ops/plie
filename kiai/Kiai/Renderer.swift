import CoreGraphics
import CoreVideo
import Foundation
import Metal
import QuartzCore
import simd

// Le rendu Metal. Chaque image se compose en trois temps :
// 1. les ailes, dessinées plume par plume dans leur propre calque (pour leur donner ensuite un halo) ;
// 2. les effets d'énergie, calculés pixel par pixel dans un calque à part, plus petit que l'image, où tout s'additionne ;
// 3. l'image elle-même : la prise de vue, puis les dessins à plat et les calques, dans l'ordre où on les a demandés.
// `Effects` décide quoi dessiner ; ce fichier ne fait que garder la liste et l'envoyer à la carte graphique.

// MARK: - Le moteur

final class Renderer {
    static let effects = ["orb": "fxOrb", "beam": "fxBeam", "blast": "fxBlast", "sun": "fxSun", "flame": "fxFlame", "ray": "fxRay",
                          "fire": "fxFire", "shield": "fxShield", "blade": "fxBlade", "crescent": "fxCrescent",
                          "cosmos": "fxCosmos", "ember": "fxEmber", "abyss": "fxAbyss", "flare": "fxFlare"]

    let device: MTLDevice
    let queue: MTLCommandQueue
    private let fxPipes: [String: MTLRenderPipelineState]
    private let veilPipe: MTLRenderPipelineState
    private let primPipe: MTLRenderPipelineState
    private let triPipe: MTLRenderPipelineState
    private let imagePipe: MTLRenderPipelineState
    private let sampler: MTLSamplerState
    private let pool: BufferPool

    /// L'image finie, à la taille de travail. C'est elle qu'on affiche, qu'on photographie et qu'on filme.
    private(set) var canvas: MTLTexture?
    private var fxLayer: MTLTexture?
    private(set) var wingLayer: MTLTexture?
    private(set) var W = 0
    private(set) var H = 0

    private var maskTexture: MTLTexture?
    private var wideTexture: MTLTexture?
    private var textureCache: CVMetalTextureCache?
    /// Ce qui doit rester en mémoire tant que la carte graphique n'a pas fini l'image en cours.
    private var keepAlive: [AnyObject] = []
    /// Trois copies tournantes de l'image finie, pour la photo et le film : celle qu'on écrit n'est jamais celle qu'on lit.
    private var copies: [MTLTexture?] = [nil, nil, nil]
    private var copyIndex = 0
    private let blank: MTLTexture
    /// Y a-t-il une silhouette pour cette image ? Où la prise de vue se place-t-elle dans l'image ?
    private var hasMask = false
    private var maskPlace = SIMD4<Float>(0, 0, 1, 1)
    private var maskMirror = false

    /// Les textes déjà tracés (onomatopées, sceaux, nom de la technique).
    private(set) lazy var texts = TextRaster(renderer: self)

    // Ce que `Effects` remplit à chaque image.
    let list = DrawList()
    let wings = DrawList()
    private(set) var fx: [(String, FxUniform)] = []
    private var fxScale: Double = 1
    private var time: Double = 0
    var shake = Frame2D()

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary() else { return nil }
        self.device = device
        self.queue = queue
        pool = BufferPool(device: device)

        func pipe(_ vertex: String, _ fragment: String, additive: Bool) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: vertex)
            d.fragmentFunction = library.makeFunction(name: fragment)
            d.colorAttachments[0].pixelFormat = .bgra8Unorm
            d.colorAttachments[0].isBlendingEnabled = true
            d.colorAttachments[0].rgbBlendOperation = .add
            d.colorAttachments[0].alphaBlendOperation = .add
            d.colorAttachments[0].sourceRGBBlendFactor = .one
            d.colorAttachments[0].sourceAlphaBlendFactor = .one
            d.colorAttachments[0].destinationRGBBlendFactor = additive ? .one : .oneMinusSourceAlpha
            d.colorAttachments[0].destinationAlphaBlendFactor = additive ? .one : .oneMinusSourceAlpha
            do { return try device.makeRenderPipelineState(descriptor: d) } catch {
                NSLog("Kiai : programme %@ refusé : %@", fragment, String(describing: error))
                return nil
            }
        }
        guard let veil = pipe("fxVertex", "fxVeil", additive: false),
              let prim = pipe("primVertex", "primFragment", additive: false),
              let tri = pipe("triVertex", "triFragment", additive: false),
              let image = pipe("imageVertex", "imageFragment", additive: false) else { return nil }
        veilPipe = veil; primPipe = prim; triPipe = tri; imagePipe = image
        var pipes: [String: MTLRenderPipelineState] = [:]
        for (name, function) in Renderer.effects {
            guard let p = pipe("fxVertex", function, additive: true) else { return nil }
            pipes[name] = p
        }
        fxPipes = pipes

        let sd = MTLSamplerDescriptor()
        sd.minFilter = .linear; sd.magFilter = .linear; sd.mipFilter = .linear
        sd.sAddressMode = .clampToEdge; sd.tAddressMode = .clampToEdge
        guard let sampler = device.makeSamplerState(descriptor: sd) else { return nil }
        self.sampler = sampler

        let bd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: 1, height: 1, mipmapped: false)
        bd.usage = [.shaderRead]
        guard let blank = device.makeTexture(descriptor: bd) else { return nil }
        var zero: UInt8 = 0
        blank.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &zero, bytesPerRow: 1)
        self.blank = blank
    }

    // MARK: Taille de travail

    /// La taille de l'image de travail. Les calques la suivent.
    func resize(width: Int, height: Int) {
        let w = max(2, width), h = max(2, height)
        guard w != W || h != H || canvas == nil else { return }
        W = w; H = h
        canvas = target(w, h, mips: false)
        fxLayer = nil
        wingLayer = nil
    }

    private func target(_ w: Int, _ h: Int, mips: Bool) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: max(2, w), height: max(2, h), mipmapped: mips)
        d.usage = [.renderTarget, .shaderRead]
        return device.makeTexture(descriptor: d)
    }

    // MARK: Textures venues du processeur

    /// Une texture couleur à partir d'octets BGRA prémultipliés (un texte, le mannequin de la démonstration).
    func texture(bgra bytes: UnsafeRawPointer, width: Int, height: Int, bytesPerRow: Int, reuse: MTLTexture? = nil) -> MTLTexture? {
        var tex = reuse
        if tex == nil || tex!.width != width || tex!.height != height {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
            d.usage = [.shaderRead]
            tex = device.makeTexture(descriptor: d)
        }
        tex?.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: bytes, bytesPerRow: bytesPerRow)
        return tex
    }

    /// Une image de la caméra, lue là où elle est, sans copie.
    func texture(from pixelBuffer: CVPixelBuffer) -> MTLTexture? {
        if textureCache == nil { CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &textureCache) }
        guard let cache = textureCache else { return nil }
        var out: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(kCFAllocatorDefault, cache, pixelBuffer, nil, .bgra8Unorm,
                                                  CVPixelBufferGetWidth(pixelBuffer), CVPixelBufferGetHeight(pixelBuffer), 0, &out)
        guard let wrapped = out, let texture = CVMetalTextureGetTexture(wrapped) else { return nil }
        keepAlive.append(wrapped)
        keepAlive.append(pixelBuffer)
        return texture
    }

    /// La silhouette de la personne pour les images à venir : un octet par pixel, 255 sur le corps. `nil` : pas de corps connu.
    func setMask(bytes: UnsafeRawPointer?, width: Int, height: Int, bytesPerRow: Int) {
        guard let bytes = bytes, width > 1, height > 1 else { hasMask = false; return }
        let wide = MaskImage.wide(bytes.assumingMemoryBound(to: UInt8.self), w: width, h: height, rowBytes: bytesPerRow)
        func fitted(_ tex: MTLTexture?, _ w: Int, _ h: Int) -> MTLTexture? {
            if let tex = tex, tex.width == w, tex.height == h { return tex }
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: w, height: h, mipmapped: false)
            d.usage = [.shaderRead]
            return device.makeTexture(descriptor: d)
        }
        maskTexture = fitted(maskTexture, width, height)
        wideTexture = fitted(wideTexture, wide.w, wide.h)
        guard let tex = maskTexture, let far = wideTexture else { hasMask = false; return }
        tex.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: bytes, bytesPerRow: bytesPerRow)
        wide.bytes.withUnsafeBytes {
            far.replace(region: MTLRegionMake2D(0, 0, wide.w, wide.h), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: wide.w)
        }
        hasMask = true
    }

    var mask: MTLTexture { hasMask ? (maskTexture ?? blank) : blank }
    /// La même silhouette, très floue.
    private var maskWide: MTLTexture { hasMask ? (wideTexture ?? blank) : blank }

    // MARK: Une image

    /// Commence une image. `scale` : taille du calque des effets par rapport à l'image.
    /// `place` : où la prise de vue se trouve dans l'image (origine, puis 1 / taille), pour y lire la silhouette.
    func begin(time: Double, fxScale: Double, place: SIMD4<Float>, mirror: Bool, shake: Frame2D) {
        list.reset(); wings.reset(); fx.removeAll(keepingCapacity: true)
        self.time = time.truncatingRemainder(dividingBy: 600)
        self.fxScale = fxScale
        self.shake = shake
        maskPlace = place; maskMirror = mirror
    }

    private func uniform(x: Double, y: Double, hw: Double, hh: Double, rot: Double, lv: Double, cA: RGB, cB: RGB,
                         p: [Double], cC: RGB?, cD: RGB?, pxScale: Float) -> FxUniform {
        var u = FxUniform()
        u.uC = SIMD2(Float(x), Float(y)); u.uH = SIMD2(Float(hw), Float(hh)); u.uRes = SIMD2(Float(W), Float(H))
        u.uRot = Float(rot); u.t = Float(time); u.lv = Float(lv)
        u.cA = SIMD4(cA, 1); u.cB = SIMD4(cB, 1)
        u.cC = SIMD4(cC ?? .white, 1); u.cD = SIMD4(cD ?? .white, 1)
        u.p = SIMD4(Float(p.count > 0 ? p[0] : 0), Float(p.count > 1 ? p[1] : 0), Float(p.count > 2 ? p[2] : 0), Float(p.count > 3 ? p[3] : 0))
        u.uM = maskPlace
        u.uK = SIMD4(pxScale, 0, maskMirror ? 1 : 0, hasMask ? 1 : 0)
        return u
    }

    /// Un effet d'énergie sur un rectangle : centre, demi-taille, rotation, en pixels de l'image.
    func effect(_ name: String, _ x: Double, _ y: Double, _ hw: Double, _ hh: Double, _ rot: Double, _ lv: Double,
                _ cA: RGB, _ cB: RGB, _ p: [Double] = [], _ cC: RGB? = nil, _ cD: RGB? = nil) {
        guard lv > 0.003, hw >= 0.5, hh >= 0.5, fx.count < 96 else { return }
        fx.append((name, uniform(x: x, y: y, hw: hw, hh: hh, rot: rot, lv: lv, cA: cA, cB: cB, p: p, cC: cC, cD: cD,
                                 pxScale: Float(1 / fxScale))))
    }

    /// Le voile d'un territoire, posé directement sur l'image.
    func veil(color: RGB, alpha: Double, x: Double, y: Double, radius: Double) {
        list.veil(uniform(x: Double(W) / 2, y: Double(H) / 2, hw: Double(W) / 2, hh: Double(H) / 2, rot: 0, lv: alpha,
                          cA: color, cB: color, p: [x, y, radius, 0], cC: nil, cD: nil, pxScale: 1))
    }

    /// Pose le calque des effets sur l'image, en lumière. À appeler une fois, à l'endroit voulu dans l'ordre des dessins.
    func composeEffects() {
        guard !fx.isEmpty else { return }
        list.image(nil, corners: fullQuad, light: true, cut: -1)
    }

    /// Pose le calque des ailes : net, puis son halo.
    func composeWings(bloom: Double) {
        guard !wings.cmds.isEmpty else { return }
        list.image(nil, corners: fullQuad, light: true, cut: -2)
        list.image(nil, corners: fullQuad, alpha: bloom, light: true, cut: -2, lod: 3)
    }

    var fullQuad: [SIMD2<Double>] {
        [SIMD2(0, 0), SIMD2(Double(W), 0), SIMD2(0, Double(H)), SIMD2(Double(W), Double(H))]
    }

    /// Envoie l'image à la carte graphique. Si `drawable` est donné, l'image y est aussi affichée, agrandie à sa taille.
    /// `capture` reçoit une copie de l'image finie une fois le travail terminé, hors du fil principal : c'est ce
    /// qu'on photographie et qu'on filme. La copie reste intacte le temps de deux ou trois images.
    @discardableResult
    func commit(drawable: CAMetalDrawable?, wait: Bool = false, capture: ((MTLTexture) -> Void)? = nil) -> Bool {
        guard let canvas = canvas, let cb = queue.makeCommandBuffer() else { return false }
        var taken: [MTLBuffer] = []
        let kept = keepAlive
        keepAlive.removeAll()
        let identity = Frame2D(res: SIMD2(Float(W), Float(H)), scale: 1, px: 1, shift: .zero, pad: .zero)

        // 1. Les ailes.
        if !wings.cmds.isEmpty {
            let k = min(1, max(0.45, 900 / Double(max(W, H))))
            let w = Int((Double(W) * k).rounded()), h = Int((Double(H) * k).rounded())
            if wingLayer == nil || wingLayer!.width != w || wingLayer!.height != h { wingLayer = target(w, h, mips: true) }
            if let layer = wingLayer {
                var f = identity; f.px = Float(k)
                let pd = pass(layer, clear: MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0))
                if let enc = cb.makeRenderCommandEncoder(descriptor: pd) {
                    encode(wings, enc, shaken: f, still: f, taken: &taken)
                    enc.endEncoding()
                }
                if let blit = cb.makeBlitCommandEncoder() { blit.generateMipmaps(for: layer); blit.endEncoding() }
            }
        }

        // 2. Les effets d'énergie.
        if !fx.isEmpty {
            let w = max(2, Int((Double(W) * fxScale).rounded())), h = max(2, Int((Double(H) * fxScale).rounded()))
            if fxLayer == nil || fxLayer!.width != w || fxLayer!.height != h { fxLayer = target(w, h, mips: false) }
            if let layer = fxLayer {
                let stride = 256
                let buf = pool.take(fx.count * stride); taken.append(buf)
                for (i, item) in fx.enumerated() {
                    var u = item.1
                    u.uK.x = Float(W) / Float(w)
                    memcpy(buf.contents() + i * stride, &u, MemoryLayout<FxUniform>.size)
                }
                let pd = pass(layer, clear: MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1))
                if let enc = cb.makeRenderCommandEncoder(descriptor: pd) {
                    enc.setFragmentTexture(mask, index: 0)
                    enc.setFragmentTexture(maskWide, index: 1)
                    enc.setFragmentSamplerState(sampler, index: 0)
                    for (i, item) in fx.enumerated() {
                        guard let p = fxPipes[item.0] else { continue }
                        enc.setRenderPipelineState(p)
                        enc.setVertexBuffer(buf, offset: i * stride, index: 0)
                        enc.setFragmentBuffer(buf, offset: i * stride, index: 0)
                        enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                    }
                    enc.endEncoding()
                }
            }
        }

        // 3. L'image.
        let pd = pass(canvas, clear: MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1))
        if let enc = cb.makeRenderCommandEncoder(descriptor: pd) {
            var s = shake; s.res = identity.res; s.px = 1
            encode(list, enc, shaken: s, still: identity, taken: &taken)
            enc.endEncoding()
        }

        // 4. L'écran.
        if let drawable = drawable {
            let pd = pass(drawable.texture, clear: MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1))
            if let enc = cb.makeRenderCommandEncoder(descriptor: pd) {
                var u = ImageUniform()
                u.p0 = SIMD4(0, 0, 1, 0); u.p1 = SIMD4(0, 1, 1, 1)
                u.mode = SIMD4(0, 0, 0, 1)
                var f = Frame2D(res: SIMD2(1, 1), scale: 1, px: 1, shift: .zero, pad: .zero)
                enc.setRenderPipelineState(imagePipe)
                enc.setVertexBytes(&u, length: MemoryLayout<ImageUniform>.size, index: 0)
                enc.setFragmentBytes(&u, length: MemoryLayout<ImageUniform>.size, index: 0)
                enc.setVertexBytes(&f, length: MemoryLayout<Frame2D>.size, index: 1)
                enc.setFragmentTexture(canvas, index: 0)
                enc.setFragmentTexture(blank, index: 1)
                enc.setFragmentSamplerState(sampler, index: 0)
                enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                enc.endEncoding()
            }
            cb.present(drawable)
        }

        var copy: MTLTexture?
        if capture != nil {
            copyIndex = (copyIndex + 1) % copies.count
            if copies[copyIndex] == nil || copies[copyIndex]!.width != canvas.width || copies[copyIndex]!.height != canvas.height {
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: canvas.width, height: canvas.height, mipmapped: false)
                d.usage = [.shaderRead]
                copies[copyIndex] = device.makeTexture(descriptor: d)
            }
            if let dst = copies[copyIndex], let blit = cb.makeBlitCommandEncoder() {
                blit.copy(from: canvas, to: dst)
                blit.endEncoding()
                copy = dst
            }
        }

        let pool = self.pool
        let buffers = taken
        cb.addCompletedHandler { _ in
            pool.give(buffers)
            _ = kept.count      // les images de la caméra restent en vie jusqu'ici
            if let copy = copy { capture?(copy) }
        }
        cb.commit()
        if wait { cb.waitUntilCompleted() }
        return true
    }

    /// Montre la dernière image finie sur un autre écran (l'écran extérieur de l'iPhone Duo), sans la recalculer.
    /// `mirror` : retournée de gauche à droite. L'image est agrandie pour couvrir l'écran, centrée.
    func show(on drawable: CAMetalDrawable, mirror: Bool) {
        guard let canvas = canvas, let cb = queue.makeCommandBuffer() else { return }
        let pd = pass(drawable.texture, clear: MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1))
        if let enc = cb.makeRenderCommandEncoder(descriptor: pd) {
            let dw = Float(drawable.texture.width), dh = Float(drawable.texture.height)
            let k = max(dw / Float(canvas.width), dh / Float(canvas.height))
            let uw = dw / (Float(canvas.width) * k) / 2, uh = dh / (Float(canvas.height) * k) / 2
            let l = mirror ? 0.5 + uw : 0.5 - uw, r = mirror ? 0.5 - uw : 0.5 + uw
            var u = ImageUniform()
            u.p0 = SIMD4(0, 0, 1, 0); u.p1 = SIMD4(0, 1, 1, 1)
            u.uv0 = SIMD4(l, 0.5 - uh, r, 0.5 - uh); u.uv1 = SIMD4(l, 0.5 + uh, r, 0.5 + uh)
            u.mode = SIMD4(0, 0, 0, 1)
            var f = Frame2D(res: SIMD2(1, 1), scale: 1, px: 1, shift: .zero, pad: .zero)
            enc.setRenderPipelineState(imagePipe)
            enc.setVertexBytes(&u, length: MemoryLayout<ImageUniform>.size, index: 0)
            enc.setFragmentBytes(&u, length: MemoryLayout<ImageUniform>.size, index: 0)
            enc.setVertexBytes(&f, length: MemoryLayout<Frame2D>.size, index: 1)
            enc.setFragmentTexture(canvas, index: 0)
            enc.setFragmentTexture(blank, index: 1)
            enc.setFragmentSamplerState(sampler, index: 0)
            enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            enc.endEncoding()
        }
        cb.present(drawable)
        cb.commit()
    }

    private func pass(_ texture: MTLTexture, clear: MTLClearColor) -> MTLRenderPassDescriptor {
        let pd = MTLRenderPassDescriptor()
        pd.colorAttachments[0].texture = texture
        pd.colorAttachments[0].loadAction = .clear
        pd.colorAttachments[0].storeAction = .store
        pd.colorAttachments[0].clearColor = clear
        return pd
    }

    private func encode(_ l: DrawList, _ enc: MTLRenderCommandEncoder, shaken: Frame2D, still: Frame2D, taken: inout [MTLBuffer]) {
        guard !l.cmds.isEmpty else { return }
        let stride = 256
        var frames = [shaken, still]
        let frameBuf = pool.take(2 * stride); taken.append(frameBuf)
        memcpy(frameBuf.contents(), &frames[0], MemoryLayout<Frame2D>.size)
        memcpy(frameBuf.contents() + stride, &frames[1], MemoryLayout<Frame2D>.size)

        var primBuf: MTLBuffer?
        if !l.prims.isEmpty {
            let b = pool.take(l.prims.count * MemoryLayout<Prim>.stride); taken.append(b)
            l.prims.withUnsafeBytes { raw in _ = memcpy(b.contents(), raw.baseAddress!, raw.count) }
            primBuf = b
        }
        var triBuf: MTLBuffer?
        if !l.tris.isEmpty {
            let b = pool.take(l.tris.count * MemoryLayout<TriVertex>.stride); taken.append(b)
            l.tris.withUnsafeBytes { raw in _ = memcpy(b.contents(), raw.baseAddress!, raw.count) }
            triBuf = b
        }
        let featherBuf = pool.take(l.feathers.count * stride); taken.append(featherBuf)
        for (i, f) in l.feathers.enumerated() {
            var u = f
            memcpy(featherBuf.contents() + i * stride, &u, MemoryLayout<TriUniform>.size)
        }
        var imageBuf: MTLBuffer?
        if !l.images.isEmpty {
            let b = pool.take(l.images.count * stride); taken.append(b)
            for (i, im) in l.images.enumerated() {
                var u = im
                memcpy(b.contents() + i * stride, &u, MemoryLayout<ImageUniform>.size)
            }
            imageBuf = b
        }
        var veilBuf: MTLBuffer?
        if !l.veils.isEmpty {
            let b = pool.take(l.veils.count * stride); taken.append(b)
            for (i, v) in l.veils.enumerated() {
                var u = v
                memcpy(b.contents() + i * stride, &u, MemoryLayout<FxUniform>.size)
            }
            veilBuf = b
        }

        enc.setFragmentSamplerState(sampler, index: 0)
        for cmd in l.cmds {
            switch cmd {
            case let .prims(start, count, isStill):
                guard let b = primBuf else { continue }
                enc.setRenderPipelineState(primPipe)
                enc.setVertexBuffer(b, offset: start * MemoryLayout<Prim>.stride, index: 0)
                enc.setVertexBuffer(frameBuf, offset: isStill ? stride : 0, index: 1)
                enc.setFragmentBuffer(frameBuf, offset: isStill ? stride : 0, index: 1)
                enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count)
            case let .tris(start, count, isStill, feather):
                guard let b = triBuf else { continue }
                enc.setRenderPipelineState(triPipe)
                enc.setVertexBuffer(b, offset: start * MemoryLayout<TriVertex>.stride, index: 0)
                enc.setVertexBuffer(frameBuf, offset: isStill ? stride : 0, index: 1)
                enc.setFragmentBuffer(frameBuf, offset: isStill ? stride : 0, index: 1)
                enc.setFragmentBuffer(featherBuf, offset: feather * stride, index: 2)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: count)
            case let .image(index, isStill):
                guard let b = imageBuf else { continue }
                // Les calques internes sont désignés par un code dans `cut` : -1 les effets, -2 les ailes.
                var texture = l.imageTextures[index]
                var u = l.images[index]
                if u.mode.y == -1 { texture = fxLayer; u.mode.y = 0 }
                if u.mode.y == -2 { texture = wingLayer; u.mode.y = 0 }
                guard let tex = texture ?? (u.mode.y == 2 ? blank : nil) else { continue }
                memcpy(b.contents() + index * stride, &u, MemoryLayout<ImageUniform>.size)
                enc.setRenderPipelineState(imagePipe)
                enc.setVertexBuffer(b, offset: index * stride, index: 0)
                enc.setFragmentBuffer(b, offset: index * stride, index: 0)
                enc.setVertexBuffer(frameBuf, offset: isStill ? stride : 0, index: 1)
                enc.setFragmentTexture(tex, index: 0)
                enc.setFragmentTexture(mask, index: 1)
                enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            case let .veil(index):
                guard let b = veilBuf else { continue }
                enc.setRenderPipelineState(veilPipe)
                enc.setVertexBuffer(b, offset: index * stride, index: 0)
                enc.setFragmentBuffer(b, offset: index * stride, index: 0)
                enc.setFragmentTexture(mask, index: 0)
                enc.setFragmentTexture(maskWide, index: 1)
                enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
        }
    }

    // MARK: Relire l'image

    /// Les octets BGRA d'une image finie : la copie reçue par `capture`, ou l'image de travail après un `commit(wait: true)`.
    func read(_ texture: MTLTexture? = nil) -> (bytes: [UInt8], width: Int, height: Int)? {
        guard let canvas = texture ?? canvas else { return nil }
        let w = canvas.width, h = canvas.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        bytes.withUnsafeMutableBytes {
            canvas.getBytes($0.baseAddress!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        }
        return (bytes, w, h)
    }

    /// Recopie une image finie dans une mémoire d'image vidéo (BGRA), pour l'enregistrement.
    static func copy(_ canvas: MTLTexture, into buffer: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return }
        let w = min(canvas.width, CVPixelBufferGetWidth(buffer)), h = min(canvas.height, CVPixelBufferGetHeight(buffer))
        canvas.getBytes(base, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
    }
}

// MARK: - Réserve de mémoires tampons

/// Les tampons envoyés à la carte graphique sont repris ici quand elle a fini, plutôt que recréés à chaque image.
final class BufferPool {
    private let device: MTLDevice
    private var free: [MTLBuffer] = []
    private let lock = NSLock()

    init(device: MTLDevice) { self.device = device }

    func take(_ bytes: Int) -> MTLBuffer {
        let need = max(bytes, 256)
        lock.lock()
        if let i = free.firstIndex(where: { $0.length >= need && $0.length <= need * 4 + 65536 }) {
            let b = free.remove(at: i)
            lock.unlock()
            return b
        }
        lock.unlock()
        var size = 4096
        while size < need { size *= 2 }
        return device.makeBuffer(length: size, options: [])!
    }

    func give(_ buffers: [MTLBuffer]) {
        lock.lock()
        free.append(contentsOf: buffers)
        if free.count > 48 { free.removeFirst(free.count - 48) }
        lock.unlock()
    }
}
