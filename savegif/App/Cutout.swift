// SAVEGIF : le détourage. L'iPhone repère le sujet d'une image et rend le fond transparent (Vision, sur l'appareil).
import CoreImage
import Vision

enum Cutout {
    /// Pourquoi le dernier détourage a échoué (pour l'auto-test).
    static var lastError = ""

    /// L'image sans son fond, ou nil si l'iPhone n'a pas trouvé de sujet (ou ne sait pas détourer).
    static func apply(_ image: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        VisionSetup.prepare(request)
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
            guard let result = request.results?.first, !result.allInstances.isEmpty else {
                lastError = "aucun sujet trouvé"
                return nil
            }
            let buffer = try result.generateMaskedImage(ofInstances: result.allInstances, from: handler,
                                                        croppedToInstancesExtent: false)
            let masked = CIImage(cvPixelBuffer: buffer)
            return FrameRenderer.context.createCGImage(masked, from: masked.extent)
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }
}
