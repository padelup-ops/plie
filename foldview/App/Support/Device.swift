import Projection
import UIKit

enum Device {
    /// L'identifiant du modèle, par exemple « iPhone17,1 ».
    static let model: String = {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }()

    static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// Combien de points d'interface dans un mètre de cet écran.
    static func pointsPerMeter(screen: UIScreen) -> CGFloat {
        CGFloat(ScreenMetrics.pointsPerMeter(model: model, nativeScale: Float(screen.nativeScale), isPad: isPad))
    }
}
