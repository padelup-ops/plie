import Foundation

/// La taille physique réelle de l'écran. Sans elle, pas de fenêtre : la pyramide de vue doit passer par les vrais
/// bords de la vitre, en millimètres, pas par des points d'interface.
///
/// On part de la finesse de la dalle (pixels par pouce), connue pour chaque modèle : elle donne la taille de n'importe
/// quelle zone de l'écran, y compris une moitié d'iPhone Duo ou un écran en zoom d'affichage.
public enum ScreenMetrics {
    /// Presque tous les iPhone depuis l'iPhone 12 : 460 pixels par pouce.
    public static let defaultPhonePixelsPerInch: Float = 460
    public static let defaultPadPixelsPerInch: Float = 264

    /// Les modèles qui s'écartent de la valeur par défaut (identifiant du modèle : pixels par pouce).
    public static let pixelsPerInchByModel: [String: Float] = [
        // 326 : dalles LCD en @2x
        "iPhone11,8": 326, "iPhone12,1": 326, "iPhone12,8": 326, "iPhone14,6": 326,
        // 458 : iPhone XS, XS Max, 11 Pro, 11 Pro Max, 12 Pro Max, 13 Pro Max, 14 Plus
        "iPhone11,2": 458, "iPhone11,4": 458, "iPhone11,6": 458, "iPhone12,3": 458, "iPhone12,5": 458,
        "iPhone13,4": 458, "iPhone14,3": 458, "iPhone14,8": 458,
        // 476 : iPhone 12 mini, 13 mini
        "iPhone13,1": 476, "iPhone14,4": 476,
        // 326 : iPad mini 5, 6 et 7
        "iPad11,1": 326, "iPad11,2": 326, "iPad14,1": 326, "iPad14,2": 326, "iPad16,1": 326, "iPad16,2": 326,
    ]

    public static func pixelsPerInch(model: String, isPad: Bool = false) -> Float {
        pixelsPerInchByModel[model] ?? (isPad || model.hasPrefix("iPad") ? defaultPadPixelsPerInch : defaultPhonePixelsPerInch)
    }

    /// Combien de points d'interface dans un mètre de vitre. `nativeScale` : pixels par point (UIScreen.nativeScale).
    public static func pointsPerMeter(model: String, nativeScale: Float, isPad: Bool = false) -> Float {
        pixelsPerInch(model: model, isPad: isPad) / max(1, nativeScale) / 0.0254
    }

    /// La taille en millimètres d'une zone donnée en points.
    public static func millimeters(points: Float, model: String, nativeScale: Float, isPad: Bool = false) -> Float {
        points / pointsPerMeter(model: model, nativeScale: nativeScale, isPad: isPad) * 1000
    }
}
