import SwiftUI
import UIKit

// L'analyse, en images : la capture défile sous un trait de lumière, chaque information lue s'allume à sa place,
// puis le panneau du verdict tombe. Rien n'est inventé pour faire joli : ce qui s'allume est ce que Tacot a lu.
// Un toucher suffit pour passer.

@MainActor @Observable
final class Scanner {
    enum Stage { case reading, finding, verdict }
    struct Spot: Identifiable { let id: String; let box: CGRect; let doubt: Bool }

    private(set) var on = false
    private(set) var stage = Stage.reading
    private(set) var image: UIImage?
    private(set) var marks: [Mark] = []
    private(set) var shown = 0
    /// Les lignes allumées sur la capture.
    private(set) var spots: [Spot] = []
    private(set) var report: Report?
    @ObservationIgnored private var hurry = false
    /// « Réduire les animations » : on lit, puis on montre le résultat.
    @ObservationIgnored var calm = false

    /// Passe à la suite sans attendre.
    func skip() { hurry = true }

    func open() {
        on = true
        hurry = false
        stage = .reading
        image = nil
        marks = []
        spots = []
        shown = 0
        report = nil
    }

    func close() { withAnimation(.easeInOut(duration: 0.35)) { on = false } }

    func look(at data: UIImage?) { withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { image = data } }

    /// Montre une annonce lue. `quick` : il y en a plusieurs à la suite.
    func tell(_ report: Report, pages: [(image: UIImage?, lines: [TextReading.Line])], quick: Bool) async {
        guard !calm else { return }
        let found = Scan.marks(report.listing)
        marks = found
        shown = 0
        spots = []
        self.report = nil
        withAnimation(.easeOut(duration: 0.25)) { stage = .finding }
        for (i, mark) in found.enumerated() {
            // La capture qui contient cette ligne passe devant.
            for page in pages {
                let boxes = mark.quotes.compactMap { q in page.lines.first { Reader.tidy($0.text) == q }?.box }
                guard !boxes.isEmpty else { continue }
                if let picture = page.image, picture !== image { image = picture; spots = [] }
                withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { for (k, b) in boxes.enumerated() { spots.append(Spot(id: "\(mark.id)-\(k)", box: b, doubt: mark.doubt)) } }
                break
            }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.62)) { shown = i + 1 }
            UIImpactFeedbackGenerator(style: mark.doubt ? .rigid : .light).impactOccurred()
            await pause(quick ? 0.14 : mark.doubt ? 0.5 : 0.32)
        }
        await pause(quick ? 0.15 : 0.35)
        withAnimation(.interpolatingSpring(stiffness: 300, damping: 14)) { self.report = report; stage = .verdict }
        if report.verdict == .fine { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        else { UIImpactFeedbackGenerator(style: report.verdict == .stop ? .heavy : .medium).impactOccurred() }
        AccessibilityNotification.Announcement("\(report.listing.carName). \(report.verdict.title). \(report.summary)").post()
        await pause(quick ? 0.7 : 1.5)
    }

    /// Un moment figé, pour les captures.
    func freeze(_ step: Int, _ report: Report, _ page: (image: UIImage?, lines: [TextReading.Line])) {
        open()
        image = page.image
        guard step > 1 else { return }
        marks = Scan.marks(report.listing)
        shown = step == 2 ? min(5, marks.count) : marks.count
        stage = step == 2 ? .finding : .verdict
        for mark in marks.prefix(shown) { for (k, q) in mark.quotes.enumerated() { if let b = page.lines.first(where: { Reader.tidy($0.text) == q })?.box { spots.append(Spot(id: "\(mark.id)-\(k)", box: b, doubt: mark.doubt)) } } }
        if step == 3 { self.report = report }
    }

    func linger(since start: Date, _ seconds: Double) async {
        guard !calm else { return }
        await pause(seconds - Date().timeIntervalSince(start))
    }

    private func pause(_ seconds: Double) async {
        let end = Date().addingTimeInterval(seconds)
        while !hurry, Date() < end, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(25)) }
    }
}

struct ScanView: View {
    let scanner: Scanner
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.colorScheme) private var scheme
    @State private var began = Date()
    /// Le trait de lumière et la capture qui défile, de 0 à 1.
    @State private var sweep = 0.0

    private let night = Color(UIColor(hex: 0x12181F))

    var body: some View {
        GeometryReader { g in
            // iPhone Duo ouvert : l'annonce à gauche, ce qui est trouvé à droite. Ailleurs, l'un sous l'autre.
            // Dans les deux cas, il reste en bas la place de la voiture.
            let open = g.size.width > 700, short = g.size.height < 700, car: CGFloat = short ? 175 : 205
            let wide = open ? min((g.size.width - 72) / 2, 440) : min(g.size.width - 48, 440)
            let high = open ? max(180, min(g.size.height - 36 - car, 430)) : max(170, min(g.size.height - 300 - car, g.size.height * 0.44, 430))
            let pair = open ? AnyLayout(HStackLayout(alignment: .top, spacing: 24)) : AnyLayout(VStackLayout(spacing: 16))
            ZStack {
                road(short)
                pair {
                    sheet(CGSize(width: wide, height: high))
                    VStack(spacing: 16) { sign; chips }.frame(width: wide)
                }
                .padding(.top, 22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                if !calm { hint(aside: short && !open) }
            }
        }
        .background(Theme.ground)
        .contentShape(Rectangle())
        .onTapGesture { scanner.skip() }
        .onAppear {
            began = Date()
            guard !calm, Launch.screen == nil || Launch.screen == "analyse-film" else { sweep = 0.45; return }
            withAnimation(.easeInOut(duration: 1.25).repeatForever(autoreverses: true)) { sweep = 1 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(scanner.report.map { $0.verdict.title } ?? tr("Lecture de l'annonce"))
        .accessibilityAddTraits([.isModal, .updatesFrequently])
    }

    // MARK: La route

    private func road(_ short: Bool) -> some View {
        Painted(paused: calm || (Launch.screen != nil && Launch.screen != "analyse-film")) { b, size, date in
            let t = date.timeIntervalSince(began) + 3
            var r = Road(width: size.width, height: size.height, focus: 0...Double(min(size.width, 520)), ground: size.height - (short ? 64 : 112), top: size.height - (short ? 270 : 318))
            r.scale = 0.74
            r.scenes = false
            r.travel = calm ? 0 : t * 210
            r.camera = scheme == .dark ? 3 : 1
            r.clock = t
            r.draw(&b)
        }
        .ignoresSafeArea()
    }

    // MARK: La capture

    private func sheet(_ size: CGSize) -> some View {
        let done = scanner.stage == .verdict
        return ZStack {
            if let image = scanner.image {
                let tall = size.width * image.size.height / max(image.size.width, 1), free = max(0, tall - size.height)
                ZStack(alignment: .topLeading) {
                    Image(uiImage: image).resizable().frame(width: size.width, height: tall)
                    ForEach(scanner.spots) { s in
                        let c = s.doubt ? Color(UIColor(hex: 0xE5354A)) : Color(UIColor(hex: 0x2BB673))
                        let w = s.box.width * size.width + 14, h = s.box.height * tall + 10, x = s.box.minX * size.width - 7, y = s.box.minY * tall - 5
                        RoundedRectangle(cornerRadius: 6).fill(c.opacity(0.2)).overlay(RoundedRectangle(cornerRadius: 6).stroke(c, lineWidth: 2.5))
                            .frame(width: w, height: h).offset(x: x, y: y)
                            // Le cadre se resserre autour de sa ligne, pas autour du coin de la capture.
                            .transition(.scale(scale: 1.25, anchor: UnitPoint(x: x / w + 0.5, y: y / h + 0.5)).combined(with: .opacity))
                    }
                }
                .frame(width: size.width, height: tall, alignment: .topLeading)
                // Un cadre qui apparaît pendant que la capture défile bouge avec elle.
                .geometryGroup()
                .offset(y: slide(free, size.height, tall))
                .frame(width: size.width, height: size.height, alignment: .top)
                .id(ObjectIdentifier(image))
                .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)).combined(with: .opacity))
            } else {
                waiting
            }
            if scanner.stage == .reading, !calm { beam(size) }
            Color.black.opacity(done ? 0.42 : 0)
            if done, let r = scanner.report { stamp(r, min(size.width, size.height) * 0.5) }
        }
        .frame(width: size.width, height: size.height)
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .padding(7).background(Color(UIColor(hex: 0x2C343D)), in: RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.28), radius: 22, y: 10)
        .rotationEffect(.degrees(done && scanner.report?.verdict == .stop ? -1.2 : 0))
    }

    /// Pendant la lecture, la capture défile. Ensuite, elle s'arrête sur la dernière ligne trouvée.
    private func slide(_ free: Double, _ high: Double, _ tall: Double) -> Double {
        if scanner.stage != .reading, let last = scanner.spots.last { return -min(free, max(0, last.box.midY * tall - high * 0.5)) }
        return -free * sweep
    }

    private func beam(_ size: CGSize) -> some View {
        let light = Color(UIColor(hex: 0x38A3FF))
        return VStack(spacing: 0) {
            LinearGradient(colors: [light.opacity(0), light.opacity(0.32)], startPoint: .top, endPoint: .bottom).frame(height: 70)
            Rectangle().fill(.white).frame(height: 3).shadow(color: light, radius: 9)
            LinearGradient(colors: [light.opacity(0.32), light.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 70)
        }
        .frame(width: size.width)
        .offset(y: (sweep - 0.5) * (size.height - 20))
        .transition(.opacity)
    }

    /// Avant que la capture soit chargée.
    private var waiting: some View {
        VStack(alignment: .leading, spacing: 14) {
            RoundedRectangle(cornerRadius: 10).fill(Color(UIColor(hex: 0xDDE6EE))).frame(height: 120)
            ForEach([1.0, 0.7, 0.85, 0.5], id: \.self) { w in
                GeometryReader { g in Capsule().fill(Color(UIColor(hex: 0xE4EAF0))).frame(width: g.size.width * w) }.frame(height: 14)
            }
            Spacer()
        }
        .padding(20).opacity(0.55 + 0.45 * sweep)
    }

    private func stamp(_ r: Report, _ size: CGFloat) -> some View {
        ZStack {
            Ring(color: .white)
            RoadSign(verdict: r.verdict, size: size).shadow(color: .black.opacity(0.35), radius: 16, y: 8)
        }
        .transition(.asymmetric(insertion: .modifier(active: Falling(done: false), identity: Falling(done: true)), removal: .opacity))
    }

    // MARK: Ce qui est trouvé

    private var sign: some View {
        let title: String, detail: String
        switch scanner.stage {
        case .reading: (title, detail) = (tr("Lecture de l'annonce…"), tr("Sur votre iPhone. Rien n'est envoyé."))
        case .finding: (title, detail) = (tr("Je vérifie que tout concorde"), Say.plural(scanner.shown, tr("information lue"), tr("informations lues")))
        case .verdict: (title, detail) = (scanner.report?.verdict.title ?? "", scanner.report?.summary ?? "")
        }
        return VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.sign(.title2)).lineLimit(2).minimumScaleFactor(0.7).contentTransition(.opacity)
            Text(detail).font(.footnote.weight(.semibold)).opacity(0.92).contentTransition(.numericText())
        }
        .foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 13)
        .background(Color(UIColor(hex: 0x1B4F9C)), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(.white, lineWidth: 2).padding(4))
    }

    private var chips: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(Array(scanner.marks.enumerated()), id: \.element.id) { i, m in
                let on = i < scanner.shown, c = m.doubt ? Color(UIColor(hex: 0xC4202E)) : Color(UIColor(hex: 0x1C7446))
                HStack(spacing: 9) {
                    Image(systemName: m.doubt ? "exclamationmark" : "checkmark").font(.footnote.weight(.black)).foregroundStyle(.white)
                        .frame(width: 26, height: 26).background(c, in: Circle())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(m.label).font(.caption2.weight(.semibold)).foregroundStyle(Theme.soft).lineLimit(1).minimumScaleFactor(0.7)
                        Text(m.value).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.55)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(c.opacity(m.doubt ? 0.9 : 0), lineWidth: 2))
                .shadow(color: .black.opacity(0.1), radius: 8, y: 3)
                .scaleEffect(on ? 1 : 0.5).opacity(on ? 1 : 0)
            }
        }
    }

    /// Écran court : le mot se range à droite, pour ne pas cacher la voiture.
    private func hint(aside: Bool) -> some View {
        VStack {
            Spacer()
            Text(tr("Touchez pour passer")).font(.footnote.weight(.semibold)).foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 7).background(night.opacity(0.55), in: Capsule()).padding(.bottom, 6)
        }
        .padding(.horizontal, 20).frame(maxWidth: .infinity, alignment: aside ? .trailing : .center)
        .offset(y: aside ? 16 : 0)
    }
}

/// Le panneau tombe de haut et se plante.
private struct Falling: ViewModifier {
    let done: Bool
    func body(content: Content) -> some View { content.scaleEffect(done ? 1 : 2.6).rotationEffect(.degrees(done ? 0 : -18)).opacity(done ? 1 : 0) }
}

/// L'onde du choc.
private struct Ring: View {
    let color: Color
    @State private var out = false
    var body: some View {
        Circle().stroke(color, lineWidth: out ? 1 : 10).frame(width: 130, height: 130).scaleEffect(out ? 2.6 : 0.8).opacity(out ? 0 : 0.9)
            .onAppear { withAnimation(.easeOut(duration: 0.75).delay(0.12)) { out = true } }
    }
}

// MARK: - L'annonce d'exemple

/// Une annonce inventée, dessinée comme une page de téléphone : pour montrer l'analyse sans rien importer.
struct SampleAd: View {
    let lines: [String]
    static let wide = 390.0, photo = 210.0, row = 33.0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Canvas { context, size in
                var b = CanvasBrush(c: context)
                b.fill(.box(0, 0, size.width, size.height, 0), .fade([Tint(0xA9CBEF), Tint(0xE7F1FA, at: 1)], Brushes.top, Brushes.low))
                b.fill(.box(0, size.height - 44, size.width, 44, 0), .hex(0x8D98A3))
                b.at(size.width / 2, size.height - 24, scale: 1.9) { Road.old(&$0) }
            }
            .frame(width: Self.wide, height: Self.photo)
            ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                Text(line).font(.system(size: i == 0 ? 19 : 16, weight: i == 0 ? .bold : .regular)).foregroundStyle(Color(UIColor(hex: 0x1F2730))).lineLimit(1).minimumScaleFactor(0.5)
                    .padding(.horizontal, 18).frame(width: Self.wide, height: Self.row, alignment: .leading)
            }
            Color.white.frame(height: 16)
        }
        .frame(width: Self.wide).background(.white)
    }

    private enum Brushes { static let top = Spot(0, 0), low = Spot(0, 200) }

    /// L'image et la place de chaque ligne.
    @MainActor static func page(_ lines: [String]) -> (image: UIImage?, lines: [TextReading.Line]) {
        let high = photo + Double(lines.count) * row + 16
        let renderer = ImageRenderer(content: SampleAd(lines: lines).environment(\.colorScheme, .light))
        renderer.scale = 2
        return (renderer.uiImage, lines.enumerated().map { i, text in
            TextReading.Line(text: text, box: CGRect(x: 18 / wide, y: (photo + Double(i) * row + 5) / high, width: min(0.9, Double(text.count) * (text == text.uppercased() ? 10.8 : 8.6) / wide), height: (row - 10) / high))
        })
    }
}
