import Foundation

// De quoi faire tourner Stage.swift (la scène de l'app) sans écran : le film filme la vraie scène, image par image.
struct Animation {
    static func easeOut(duration: Double) -> Animation { Animation() }
    static func easeIn(duration: Double) -> Animation { Animation() }
    static func spring(duration: Double, bounce: Double = 0) -> Animation { Animation() }
    static func smooth(duration: Double) -> Animation { Animation() }
    func delay(_ s: Double) -> Animation { self }
}
func withAnimation(_ a: Animation, _ body: () -> Void) { body() }

/// Remplace DispatchQueue.main.async : ce qui est demandé pendant une image s'exécute juste après elle.
enum Soon {
    static var jobs: [() -> Void] = []
    static func run(_ job: @escaping () -> Void) { jobs.append(job) }
    static func drain() { while !jobs.isEmpty { let now = jobs; jobs = []; now.forEach { $0() } } }
}

/// Les sons et vibrations de l'app : on note seulement leurs instants, pour caler la bande-son.
enum Feel {
    static var time = 0.0
    static var log: [(String, Double)] = []
    static func press(_ s: Double) { log.append(("press", time)) }
    static func pop() { log.append(("pop", time)) }
    static func strain(_ s: Double) { log.append(("craque", time)) }
    static func shatter() { log.append(("casse", time)) }
    static func land() { log.append(("land", time)) }
    static func pour() { log.append(("pour", time)) }
}

struct Axes: Equatable {
    var x: SIMD3<Double>, y: SIMD3<Double>, z: SIMD3<Double>
    init(_ rx: Double, _ ry: Double, _ rz: Double) {
        let (cx, sx, cy, sy, cz, sz) = (cos(rx), sin(rx), cos(ry), sin(ry), cos(rz), sin(rz))
        x = SIMD3(cz * cy, sz * cy, -sy)
        y = SIMD3(cz * sy * sx - sz * cx, sz * sy * sx + cz * cx, cy * sx)
        z = SIMD3(cz * sy * cx + sz * sx, sz * sy * cx - cz * sx, cy * cx)
    }
}
