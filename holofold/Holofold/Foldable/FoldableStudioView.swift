import SwiftUI

// MARK: - Le conteneur du studio
//
// La scène 3D est le contenu principal, le panneau de commandes le contenu secondaire. Sur iOS 27.1, c'est une
// `ArrangementView` : le système sait ainsi lequel des deux contenus est le principal. Leur place, elle, vient de
// la mise en page de l'app (`SpatialLayoutEngine`), calculée à partir des zones réservées de la fenêtre, parce que
// la scène doit pouvoir s'étendre sur les deux moitiés d'un écran plié (l'objet dans le coin), ce qu'aucune
// disposition toute faite ne propose. Les dispositions du système (`.split`, `.overlay`) restent disponibles pour
// les essais sur simulateur (« -arrange 1 » ou « -arrange 2 »).
//
// Dans tous les cas la vue 3D garde la même identité : changer de disposition la déplace, sans la recréer.

extension View {
    /// Pose la vue dans ce rectangle de la fenêtre (origine en haut à gauche).
    func placed(in rect: CGRect) -> some View {
        let r = rect.isNull || rect.isInfinite ? CGRect.zero : rect
        return frame(width: max(0, r.width), height: max(0, r.height))
            .position(x: r.midX, y: r.midY)
    }
}

/// La scène et le panneau, chacun à la place que la mise en page lui donne.
struct StudioFrame<Primary: View, Secondary: View>: View {
    let plan: SpatialPlan
    let primary: Primary
    let secondary: Secondary

    var body: some View {
        ZStack(alignment: .topLeading) {
            primary.placed(in: plan.stage)
            if let panel = plan.panel {
                secondary.placed(in: panel)
            }
        }
    }
}

#if DUO_SDK
/// Le style d'arrangement de l'app : le contenu principal et le contenu secondaire sont posés là où la mise en
/// page le dit, pli compris.
@available(iOS 27.1, *)
struct StudioArrangementStyle: ArrangementViewStyle {
    let plan: SpatialPlan

    func makeBody(configuration: Configuration) -> some View {
        StudioFrame(plan: plan, primary: configuration.primary, secondary: configuration.secondary)
    }
}
#endif

struct StudioContainer<Stage: View, Panel: View>: View {
    let plan: SpatialPlan
    /// 0 : la disposition de l'app. 1 et 2, pour les essais : côte à côte et superposée, telles que le système les fait.
    let system: Int
    let stage: Stage
    let panel: Panel

    init(plan: SpatialPlan, system: Int = 0, @ViewBuilder stage: () -> Stage, @ViewBuilder panel: () -> Panel) {
        self.plan = plan
        self.system = system
        self.stage = stage()
        self.panel = panel()
    }

    var body: some View {
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            arranged
        } else {
            StudioFrame(plan: plan, primary: stage, secondary: panel)
        }
        #else
        StudioFrame(plan: plan, primary: stage, secondary: panel)
        #endif
    }

    #if DUO_SDK
    @available(iOS 27.1, *)
    @ViewBuilder
    private var arranged: some View {
        switch system {
        case 1:
            ArrangementView { stage } secondary: { panel }
                .arrangementViewStyle(.split)
        case 2:
            ArrangementView { stage } secondary: { panel }
                .arrangementViewStyle(.overlay)
        default:
            ArrangementView { stage } secondary: { panel }
                .arrangementViewStyle(StudioArrangementStyle(plan: plan))
        }
    }
    #endif
}
