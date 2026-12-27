// Fabrique un WebP animé et un WebP fixe à partir d'images de synthèse, pour vérifier l'appel à libwebp.
import Foundation

let side = 512
func frame(_ t: Int) -> [UInt8] {
    var px = [UInt8](repeating: 0, count: side * side * 4)
    let cx = 128 + t * 24, cy = 256
    for y in 0..<side {
        for x in 0..<side {
            let d = (x - cx) * (x - cx) + (y - cy) * (y - cy)
            if d < 90 * 90 {
                let i = (y * side + x) * 4
                px[i] = UInt8(40 + t * 15); px[i + 1] = 232; px[i + 2] = 112; px[i + 3] = 255
            }
        }
    }
    return px
}
let frames = (0..<12).map(frame)
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp/webptest.webp"
do {
    let animated = try WebP.animated(rgba: frames, width: side, height: side, delayMS: 100, quality: 60)
    try animated.write(to: URL(fileURLWithPath: out))
    let still = try WebP.still(rgba: frames[0], width: side, height: side, quality: 60)
    try still.write(to: URL(fileURLWithPath: out + ".still.webp"))
    print("animé : \(animated.count) octets ; fixe : \(still.count) octets")
} catch {
    print("ÉCHEC : \(error)")
    exit(1)
}
