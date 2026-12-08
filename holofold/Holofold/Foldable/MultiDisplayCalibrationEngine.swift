import UIKit
import simd

// MARK: - La calibration, écran par écran
//
// Chaque écran a sa taille physique et ses propres corrections. Les réglages de calibration du spectateur
// (`Tuning.scale`, `hingeTrim`, les inversions d'axes…) sont la copie de travail de l'écran en service ; ceux des
// autres écrans attendent dans `Tuning.displays`. Quand l'app change d'écran, la copie de travail est rangée sous
// le nom de l'écran quitté et celle de l'écran rejoint est chargée. Un écran jamais calibré part des valeurs par
// défaut : il n'hérite jamais des corrections d'un autre.

/// Ce que le système dit de l'écran qui montre la fenêtre.
struct DisplayReading: Equatable {
    /// Points d'image par point d'interface, zoom d'affichage compris.
    var nativeScale: Float = 3
    /// Le grand côté de l'écran, en points d'image puis en points d'interface.
    var nativeLong: Float = 0
    var pointsLong: Float = 0
    /// L'écran entier en points d'image, tel que le système l'annonce.
    var nativePixels = SIMD2<Float>(0, 0)
    var maximumFramesPerSecond = 60
    var pad = false

    init() {}

    init(screen: UIScreen, pad: Bool) {
        nativeScale = Float(screen.nativeScale)
        nativePixels = SIMD2<Float>(Float(screen.nativeBounds.width), Float(screen.nativeBounds.height))
        nativeLong = Float(max(screen.nativeBounds.width, screen.nativeBounds.height))
        pointsLong = Float(max(screen.bounds.width, screen.bounds.height))
        maximumFramesPerSecond = screen.maximumFramesPerSecond
        self.pad = pad
    }
}

enum MultiDisplayCalibrationEngine {
    // MARK: Les corrections du spectateur

    /// Les corrections de l'écran en service, telles qu'elles sont dans les réglages.
    static func working(_ tuning: Tuning) -> DisplayCalibration {
        var c = DisplayCalibration()
        c.scale = tuning.scale
        c.flipX = tuning.flipX
        c.flipY = tuning.flipY
        c.swapAxes = tuning.swapAxes
        c.hingeTrim = tuning.hingeTrim
        c.tiltTrim = tuning.tiltTrim
        c.cameraOnWall = tuning.cameraOnWall
        c.cameraAcross = tuning.cameraAcross
        c.cameraAuto = tuning.cameraAuto
        c.viewDistance = tuning.viewDistance
        return c
    }

    static func load(_ c: DisplayCalibration, into tuning: inout Tuning) {
        tuning.scale = c.scale
        tuning.flipX = c.flipX
        tuning.flipY = c.flipY
        tuning.swapAxes = c.swapAxes
        tuning.hingeTrim = c.hingeTrim
        tuning.tiltTrim = c.tiltTrim
        tuning.cameraOnWall = c.cameraOnWall
        tuning.cameraAcross = c.cameraAcross
        tuning.cameraAuto = c.cameraAuto
        tuning.viewDistance = c.viewDistance
    }

    /// Les réglages une fois passés sur l'écran `role`. Tout le reste (objet exposé, profondeur, mode de rendu,
    /// suivi) est laissé tel quel : seules les corrections propres à l'écran changent de main.
    static func switched(_ tuning: Tuning, to role: DisplayRole) -> Tuning {
        guard tuning.calibrationRole != role.rawValue else { return tuning }
        var next = tuning
        next.displays[tuning.calibrationRole] = working(tuning)
        load(next.displays[role.rawValue] ?? DisplayCalibration(), into: &next)
        next.calibrationRole = role.rawValue
        return next
    }

    /// Les corrections enregistrées pour un écran, qu'il soit en service ou non.
    static func calibration(_ tuning: Tuning, for role: DisplayRole) -> DisplayCalibration {
        tuning.calibrationRole == role.rawValue ? working(tuning) : (tuning.displays[role.rawValue] ?? DisplayCalibration())
    }

    // MARK: La taille réelle

    struct Measure: Equatable {
        var geometry: ScreenGeometry
        var panel: DisplayPanel?
        var source: PanelSource
    }

    /// Tout ce que l'on sait de la zone de `bounds` points qui montre la scène.
    /// - `role` : l'écran sur lequel se trouve la fenêtre. Si sa dalle est connue pour ce modèle, c'est sa densité
    ///   qui sert, et non celle d'un autre écran du même appareil.
    /// - `trim` : la correction « taille réelle » du spectateur pour cet écran (1 : rien à corriger).
    static func measure(bounds: CGSize, safeArea: UIEdgeInsets, reading: DisplayReading, orientation: UIInterfaceOrientation,
                        machine: String, role: DisplayRole, trim: Float, hinge: Double?) -> Measure {
        let panel = FoldableCatalog.panel(machine: machine, role: role)
        let pixelsPerInch: Float
        let verified: Bool
        let source: PanelSource
        var perMeter: Float
        if let panel, reading.nativeScale > 0 {
            // La densité de la dalle et l'échelle en vigueur suffisent : points par pouce, puis par mètre.
            pixelsPerInch = panel.pixelsPerInch
            verified = false
            source = panel.source
            perMeter = pixelsPerInch / reading.nativeScale / 0.0254
        } else {
            let found = ScreenCalibrationEngine.density(machine: machine, scale: reading.nativeScale, pad: reading.pad)
            pixelsPerInch = found.pixelsPerInch
            verified = found.verified
            source = found.verified ? .modelTable : .family
            perMeter = ScreenCalibrationEngine.pointsPerMeter(nativeLong: reading.nativeLong, pointsLong: reading.pointsLong,
                                                              pixelsPerInch: pixelsPerInch)
        }
        perMeter /= max(0.5, trim)

        var g = ScreenGeometry()
        g.points = SIMD2<Float>(Float(bounds.width), Float(bounds.height))
        g.scale = reading.nativeScale
        g.pixels = g.points * g.scale
        g.pixelsPerInch = pixelsPerInch
        g.densityVerified = verified
        g.pointsPerMeter = perMeter
        g.pixelsPerMeter = perMeter * g.scale
        g.size = g.points / perMeter
        g.safeArea = SIMD4<Float>(Float(safeArea.top), Float(safeArea.left), Float(safeArea.bottom), Float(safeArea.right)) / perMeter
        g.orientation = orientation.rawValue
        g.hinge = hinge.map { Float($0) }
        g.cameraMount = ScreenCalibrationEngine.nominalMount(size: g.size, orientation: orientation)
        return Measure(geometry: g, panel: panel, source: source)
    }

    // MARK: Le profil en service

    /// Le profil de l'écran en service : la dalle, la zone dessinée, la projection, le point de vue de repos et
    /// les corrections propres à cet écran.
    static func profile(state: FoldState, stage: StageFold, measure: Measure, usable: CGRect, layout: Layout,
                        calibration: DisplayCalibration, hinge: Double?) -> any FoldableDisplayProfile {
        var setup = DisplaySetup()
        setup.panel = measure.panel
        setup.geometry = measure.geometry
        setup.usable = usable
        setup.projection = layout
        setup.rest = layout.corner ? Viewpoint(turn: 0, rise: 0.87, distance: 0.42) : Viewpoint(turn: 0, rise: 0, distance: 0.4)
        setup.calibration = calibration
        setup.source = measure.source
        switch state.role {
        case .single:
            return SingleDisplayProfile(setup: setup)
        case .outer:
            return OuterDisplayProfile(posture: state.posture, setup: setup)
        case .inner:
            if let fold = state.fold, state.posture == .laptop || state.posture == .book {
                return FoldedDisplayProfile(posture: state.posture, setup: setup, fold: fold,
                                            hinge: FoldGeometryEngine.opening(hinge: hinge ?? 180, trim: calibration.hingeTrim),
                                            spansFold: stage.split != nil)
            }
            return InnerDisplayProfile(setup: setup)
        }
    }
}
