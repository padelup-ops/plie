import Foundation
import SwiftUI

// MARK: - Le réglage guidé de la vue
//
// Comme chez l'opticien : pour chaque réglage, deux propositions, « 1 » et « 2 ». Le spectateur les essaie l'une
// après l'autre en regardant le cube de test, puis dit laquelle est la meilleure. Quelques réponses suffisent à
// cerner la bonne valeur. Quatre réglages se suivent : le sens du mouvement, l'angle du pli, la force du relief et
// la stabilité de l'image.
//
// L'idée d'un examen « 1 ou 2 » et la façon de resserrer la recherche viennent du projet libre Ghostlight
// (copyright 2026 Nyllon LLC, licence MIT, voir LICENSE-Ghostlight.txt) ; le code est celui de Fold Holo.

/// Cherche la valeur préférée d'un réglage par comparaisons de deux propositions.
///
/// On tient pour chaque valeur possible une vraisemblance. Les deux propositions sont prises de part et d'autre
/// de ce qui reste plausible ; chaque réponse rend plus vraisemblables les valeurs proches de la proposition
/// préférée. La recherche s'arrête quand ce qui reste plausible est plus étroit que la plus petite différence que
/// l'on sait voir (`notice`), ou après `rounds` questions.
struct PairSearch: Equatable {
    let range: ClosedRange<Float>
    /// La plus petite différence qui se remarque.
    let notice: Float
    /// Le nombre de questions au plus.
    let rounds: Int
    private(set) var asked = 0
    private(set) var settled = false
    private var weights: [Float]

    static let bins = 201

    init(range: ClosedRange<Float>, notice: Float, rounds: Int) {
        self.range = range
        self.notice = max(0.000001, notice)
        self.rounds = max(1, rounds)
        weights = [Float](repeating: 1 / Float(PairSearch.bins), count: PairSearch.bins)
    }

    private func value(_ bin: Int) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * Float(bin) / Float(PairSearch.bins - 1)
    }

    /// La valeur en dessous de laquelle se trouve la part `share` de ce qui reste plausible.
    private func quantile(_ share: Float) -> Float {
        var sum: Float = 0
        for i in 0..<PairSearch.bins {
            sum += weights[i]
            if sum >= share { return value(i) }
        }
        return range.upperBound
    }

    /// La meilleure estimation du moment : la moyenne de ce qui reste plausible.
    var best: Float {
        var sum: Float = 0
        for i in 0..<PairSearch.bins { sum += weights[i] * value(i) }
        return sum
    }

    /// La largeur de ce qui reste plausible (deux écarts-types).
    var spread: Float {
        let mean = best
        var sum: Float = 0
        for i in 0..<PairSearch.bins {
            let d = value(i) - mean
            sum += weights[i] * d * d
        }
        return 2 * sum.squareRoot()
    }

    /// Les deux propositions à comparer : assez éloignées pour que la différence se voie.
    var pair: (first: Float, second: Float) {
        var a = quantile(0.22), b = quantile(0.78)
        let least = min(notice * 1.2, range.upperBound - range.lowerBound)
        if b - a < least {
            let middle = max(range.lowerBound + least / 2, min(range.upperBound - least / 2, (a + b) / 2))
            a = middle - least / 2
            b = middle + least / 2
        }
        return (a, b)
    }

    var done: Bool { settled || asked >= rounds || spread <= notice }

    private mutating func scale(_ factor: (Float) -> Float) {
        var sum: Float = 0
        for i in 0..<PairSearch.bins {
            weights[i] *= factor(value(i))
            sum += weights[i]
        }
        guard sum > 0, sum.isFinite else {
            weights = [Float](repeating: 1 / Float(PairSearch.bins), count: PairSearch.bins)
            return
        }
        for i in 0..<PairSearch.bins { weights[i] /= sum }
    }

    /// Le spectateur préfère la première proposition (ou la seconde).
    mutating func prefer(first: Bool) {
        guard !done else { return }
        let now = pair
        let chosen = first ? now.first : now.second, other = first ? now.second : now.first
        let blur = max(notice * 1.2, 0.12 * abs(now.second - now.first))
        // Une réponse peut être une erreur : elle ne condamne jamais tout à fait une valeur.
        scale { x in 0.94 / (1 + exp((abs(x - chosen) - abs(x - other)) / blur)) + 0.03 }
        asked += 1
    }

    /// Le spectateur ne voit pas de différence : la bonne valeur est entre les deux, et la recherche s'arrête.
    mutating func same() {
        guard !done else { return }
        let now = pair
        let middle = (now.first + now.second) / 2
        let blur = max(0.35 * abs(now.second - now.first), notice * 0.9)
        scale { x in exp(-(x - middle) * (x - middle) / (2 * blur * blur)) }
        asked += 1
        settled = true
    }
}

/// Les étapes de l'examen, dans l'ordre.
enum ExamStep: Int, CaseIterable {
    case direction, fold, depth, steady

    var title: String {
        switch self {
        case .direction: return T("Sens du mouvement", "Direction of movement")
        case .fold: return T("Angle du pli", "Fold angle")
        case .depth: return T("Force du relief", "Depth strength")
        case .steady: return T("Stabilité", "Steadiness")
        }
    }

    var question: String {
        switch self {
        case .direction:
            return T("Penchez-vous à gauche puis à droite. Avec quel choix le cube se comporte-t-il comme un vrai objet posé là ?",
                     "Lean left, then right. With which choice does the cube behave like a real object standing there?")
        case .fold:
            return T("Regardez la tige dorée là où elle passe le pli. Avec quel choix est-elle la plus droite ?",
                     "Look at the golden rod where it crosses the fold. With which choice is it straightest?")
        case .depth:
            return T("Bougez doucement la tête d'un côté à l'autre. Avec quel choix le cube paraît-il le plus solide, sans glisser ?",
                     "Move your head gently from side to side. With which choice does the cube look most solid, without sliding?")
        case .steady:
            return T("Restez immobile, puis bougez un peu. Avec quel choix l'image est-elle calme sans être en retard ?",
                     "Stay still, then move a little. With which choice is the picture calm without lagging?")
        }
    }

    /// La recherche de cette étape ; rien pour le sens du mouvement, qui n'a que deux valeurs.
    var search: PairSearch? {
        switch self {
        case .direction: return nil
        case .fold: return PairSearch(range: -12...18, notice: 1.5, rounds: 4)
        case .depth: return PairSearch(range: 0.7...1.6, notice: 0.1, rounds: 4)
        case .steady: return PairSearch(range: 0.15...0.85, notice: 0.1, rounds: 4)
        }
    }

    /// Écrit une valeur de cette étape dans les réglages. Pour le sens : 0 tel quel, 1 inversé.
    func write(_ value: Float, to tuning: inout Tuning) {
        switch self {
        case .direction: tuning.flipX = value >= 0.5
        case .fold: tuning.hingeTrim = max(-20, min(20, value))
        case .depth: tuning.sensitivity = max(0.5, min(2, value))
        case .steady: tuning.smoothing = max(0, min(1, value))
        }
    }

    func read(_ tuning: Tuning) -> Float {
        switch self {
        case .direction: return tuning.flipX ? 1 : 0
        case .fold: return tuning.hingeTrim
        case .depth: return tuning.sensitivity
        case .steady: return tuning.smoothing
        }
    }
}

/// L'examen en cours : l'étape, sa recherche, la proposition regardée, et les réglages d'avant pour pouvoir annuler.
struct ViewExam: Equatable {
    let before: Tuning
    private(set) var step: ExamStep? = .direction
    private(set) var search: PairSearch?
    /// La proposition appliquée en ce moment : 0 la première, 1 la seconde.
    private(set) var lens = 0

    init(before: Tuning) {
        self.before = before
    }

    /// Les deux propositions de l'étape en cours.
    var pair: (first: Float, second: Float)? {
        guard let step else { return nil }
        if let search { return search.pair }
        guard step == .direction else { return nil }
        // Le sens : d'abord celui d'avant l'examen, puis l'autre.
        let kept: Float = before.flipX ? 1 : 0
        return (first: kept, second: 1 - kept)
    }

    /// Où en est l'examen, de 0 à 1.
    var progress: Float {
        guard let step else { return 1 }
        return Float(step.rawValue) / Float(ExamStep.allCases.count)
    }

    /// Applique la proposition regardée aux réglages.
    func apply(to tuning: inout Tuning) {
        guard let step, let pair else { return }
        step.write(lens == 0 ? pair.first : pair.second, to: &tuning)
    }

    mutating func look(_ which: Int) {
        lens = which == 0 ? 0 : 1
    }

    /// La réponse du spectateur : 0 la première est meilleure, 1 la seconde, `nil` pas de différence. Écrit dans
    /// les réglages la valeur retenue quand l'étape est finie, et passe à la suivante.
    mutating func answer(_ which: Int?, tuning: inout Tuning) {
        guard let step, let pair else { return }
        if var now = search {
            if let which { now.prefer(first: which == 0) } else { now.same() }
            search = now
            guard now.done else {
                lens = 0
                return
            }
            step.write(now.best, to: &tuning)
        } else {
            // Deux valeurs seulement : la préférée, ou celle d'avant s'il n'y a pas de différence.
            step.write(which == 1 ? pair.second : pair.first, to: &tuning)
        }
        advance()
    }

    /// Laisse ce réglage comme il était avant l'examen et passe au suivant.
    mutating func skip(tuning: inout Tuning) {
        guard let step else { return }
        step.write(step.read(before), to: &tuning)
        advance()
    }

    private mutating func advance() {
        guard let step else { return }
        let next = ExamStep(rawValue: step.rawValue + 1)
        self.step = next
        search = next?.search
        lens = 0
    }

    /// Remet les quatre réglages de l'examen comme avant.
    func restore(_ tuning: inout Tuning) {
        for step in ExamStep.allCases { step.write(step.read(before), to: &tuning) }
    }
}

/// Le panneau de l'examen, sous le cube de test.
struct ExamPanel: View {
    @EnvironmentObject private var settings: Settings
    @State private var exam: ViewExam?
    /// Appelé à la fin, que l'examen soit gardé ou annulé.
    let done: () -> Void

    init(done: @escaping () -> Void) {
        self.done = done
    }

    var body: some View {
        VStack {
            Spacer()
            VStack(alignment: .leading, spacing: 10) {
                if let exam {
                    if let step = exam.step {
                        running(exam, step)
                    } else {
                        finished(exam)
                    }
                }
            }
            .padding(14)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(10)
            .frame(maxWidth: 480)
        }
        .tint(Color(hex: 0x7AD7FF))
        .onAppear {
            guard exam == nil else { return }
            let fresh = ViewExam(before: settings.tuning)
            exam = fresh
            fresh.apply(to: &settings.tuning)
        }
    }

    private func change(_ body: (inout ViewExam, inout Tuning) -> Void) {
        guard var now = exam else { return }
        var tuning = settings.tuning
        body(&now, &tuning)
        now.apply(to: &tuning)
        exam = now
        settings.tuning = tuning
    }

    @ViewBuilder
    private func running(_ exam: ViewExam, _ step: ExamStep) -> some View {
        HStack {
            Text(step.title).font(.subheadline.weight(.semibold))
            Spacer()
            Text("\(step.rawValue + 1) / \(ExamStep.allCases.count)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        ProgressView(value: Double(exam.progress))
        Text(step.question)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        // Les deux propositions : en toucher une l'applique tout de suite, pour comparer.
        Picker(T("Proposition regardée", "Choice shown"), selection: Binding(get: { exam.lens }, set: { which in change { now, _ in now.look(which) } })) {
            Text("1").tag(0)
            Text("2").tag(1)
        }
        .pickerStyle(.segmented)
        HStack(spacing: 8) {
            Button(T("1 est mieux", "1 is better")) { change { now, tuning in now.answer(0, tuning: &tuning) } }
            Button(T("Pareil", "Same")) { change { now, tuning in now.answer(nil, tuning: &tuning) } }
            Button(T("2 est mieux", "2 is better")) { change { now, tuning in now.answer(1, tuning: &tuning) } }
        }
        .buttonStyle(.bordered)
        .font(.footnote.weight(.semibold))
        .frame(maxWidth: .infinity)
        HStack {
            Button(T("Annuler", "Cancel")) {
                var tuning = settings.tuning
                exam.restore(&tuning)
                settings.tuning = tuning
                done()
            }
            Spacer()
            Button(T("Passer", "Skip")) { change { now, tuning in now.skip(tuning: &tuning) } }
        }
        .font(.subheadline)
    }

    @ViewBuilder
    private func finished(_ exam: ViewExam) -> some View {
        Text(T("Réglage terminé", "Setup complete")).font(.subheadline.weight(.semibold))
        Text(T("Les réglages retenus sont appliqués. Regardez le cube en bougeant la tête : s'il vous paraît moins bien qu'avant, reprenez les anciens réglages.",
               "The chosen settings are applied. Look at the cube while moving your head: if it looks worse than before, go back to the old settings."))
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        HStack {
            Button(T("Reprendre les anciens", "Go back to the old ones")) {
                var tuning = settings.tuning
                exam.restore(&tuning)
                settings.tuning = tuning
                done()
            }
            Spacer()
            Button(T("Garder", "Keep")) { done() }
                .fontWeight(.semibold)
        }
        .font(.subheadline)
    }
}
