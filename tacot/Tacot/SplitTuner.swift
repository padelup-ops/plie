import SwiftUI
import UIKit

/// iPhone Duo ouvert : demande au système de poser la liste et la fiche côte à côte, moitié-moitié, au lieu de les superposer.
struct SplitTuner: UIViewControllerRepresentable {
    let half: CGFloat

    func makeUIViewController(context: Context) -> Tuner { Tuner() }
    func updateUIViewController(_ tuner: Tuner, context: Context) {
        tuner.half = half
        tuner.tune()
    }

    final class Tuner: UIViewController {
        var half: CGFloat = 0
        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
        }
        override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); tune() }
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            tune()
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.report() }
        }

        func tune() {
            guard let split = splitViewController, half > 0, ["B", "C"].contains(Launch.probe) else { return }
            split.preferredSplitBehavior = .tile
            split.preferredDisplayMode = Desk.shared.columns == .detailOnly ? .secondaryOnly : .oneBesideSecondary
            split.minimumPrimaryColumnWidth = 280
            split.maximumPrimaryColumnWidth = 600
            if Launch.probe == "B" { split.preferredPrimaryColumnWidth = half }
            if #available(iOS 26.0, *) { split.minimumSecondaryColumnWidth = 280 }
        }

        func report() {
            var lines = ["essai \(Launch.probe) écran \(Launch.screen ?? "")"]
            if let s = splitViewController {
                lines.append("mode \(s.displayMode.rawValue) voulu \(s.preferredDisplayMode.rawValue) conduite \(s.splitBehavior.rawValue) voulue \(s.preferredSplitBehavior.rawValue)")
                lines.append("vue \(s.view.bounds) gauche \(s.primaryColumnWidth) replié \(s.isCollapsed)")
                if #available(iOS 26.0, *) { lines.append("mini à droite \(s.minimumSecondaryColumnWidth) voulu à droite \(s.preferredSecondaryColumnWidth)") }
            } else { lines.append("pas de conteneur") }
            try? lines.joined(separator: "\n").write(to: URL.documentsDirectory.appendingPathComponent("sonde-\(Launch.probe).txt"), atomically: true, encoding: .utf8)
        }
    }
}
