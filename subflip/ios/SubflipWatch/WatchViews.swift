import SwiftUI
import WidgetKit

/// Où l'on va depuis l'écran principal.
enum Place: Hashable {
    case payment(Payment)
    case day([Payment])
}

/// Trois pages, qu'on fait défiler avec la couronne : maintenant, le mois, et la suite.
struct RootView: View {
    let data: WidgetData
    let today: Int
    let month: Int

    @State private var page = RootView.startPage
    @State private var path: [Place] = []

    /// « -page 1 » : la page des captures.
    private static var startPage: Int {
        let arguments = ProcessInfo.processInfo.arguments
        guard let i = arguments.firstIndex(of: "-page"), i + 1 < arguments.count else { return 0 }
        return Int(arguments[i + 1]) ?? 0
    }

    var body: some View {
        #if targetEnvironment(simulator)
        if page == 4 { FacePreview(data: data, today: today, month: month) } else { screens }
        #else
        screens
        #endif
    }

    @ViewBuilder
    private var screens: some View {
        if data.json == nil {
            NoteScreen(text: french ? "Ouvrez Subflip sur votre iPhone" : "Open Subflip on your iPhone")
        } else if !data.covers(today) {
            NoteScreen(text: data.text("stale"))
        } else if data.empty {
            NoteScreen(text: data.text("empty"))
        } else {
            NavigationStack(path: $path) {
                TabView(selection: $page) {
                    NowPage(data: data, today: today, month: month, open: open).tag(0)
                    MonthPage(data: data, today: today, month: month, open: open).tag(1)
                    NextPage(data: data, today: today).tag(2)
                }
                .tabViewStyle(.verticalPage)
                .navigationDestination(for: Place.self) { place in
                    switch place {
                    case .payment(let payment): PaymentPage(data: data, today: today, payment: payment)
                    case .day(let payments): DayPage(data: data, today: today, payments: payments)
                    }
                }
            }
            .onAppear {
                // « -page 3 » : la fiche du prochain paiement (« -page 4 » : les complications).
                if page == 3, let next = data.next(today, count: 1).first {
                    page = 0
                    path = [.payment(next)]
                }
            }
        }
    }

    private func open(_ payments: [Payment]) {
        guard let first = payments.first else { return }
        path.append(payments.count == 1 ? .payment(first) : .day(payments))
    }
}

/// Ce qui reste à payer ce mois-ci, les sept jours qui viennent sur un fil, et le prochain paiement.
struct NowPage: View {
    let data: WidgetData
    let today: Int
    let month: Int
    let open: ([Payment]) -> Void

    var body: some View {
        let next = data.next(today, count: 1).first
        VStack(alignment: .leading, spacing: 0) {
            Text(data.text("left"))
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(data.amount(today: today, month: month))
                .font(.system(size: 38, weight: .bold))
                .tracking(-1.2)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.45)
            Spacer(minLength: 2)
            WeekThread(data: data, today: today, open: open)
                .frame(height: 40)
                .padding(.horizontal, -10)
            Spacer(minLength: 2)
            if let next = next {
                Button { open([next]) } label: { PaymentRow(data: data, today: today, payment: next, price: true) }
                    .buttonStyle(.plain)
            } else {
                Text(data.text("none")).font(.system(size: 14)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .navigationTitle(data.months.first { $0.index == month }?.title ?? "Subflip")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Aujourd'hui et les six jours suivants : un fil, une pièce les jours de paiement.
struct WeekThread: View {
    let data: WidgetData
    let today: Int
    let open: ([Payment]) -> Void

    var body: some View {
        let soon = Dictionary(grouping: data.next(today, count: 40).filter { $0.day < today + 7 }) { $0.day - today }
        GeometryReader { box in
            let pitch = box.size.width / 7, y: CGFloat = 13
            ZStack(alignment: .topLeading) {
                Path { p in
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: pitch / 2, y: y))
                }
                .stroke(threadGreen, lineWidth: 1.8)
                Path { p in
                    p.move(to: CGPoint(x: pitch / 2, y: y))
                    p.addLine(to: CGPoint(x: box.size.width, y: y))
                }
                .stroke(Color.white.opacity(0.22), lineWidth: 1.6)
                ForEach(0..<7, id: \.self) { i in
                    let x = pitch * (CGFloat(i) + 0.5)
                    if let due = soon[i], let first = due.first {
                        ZStack {
                            Circle().fill(Color.black).frame(width: 29, height: 29)
                            CoinView(payment: first, size: 24)
                            if i == 0 { Circle().strokeBorder(threadGreen, lineWidth: 1.8).frame(width: 29, height: 29) }
                        }
                        .overlay(alignment: .bottomTrailing) { if due.count > 1 { CountBadge(count: due.count) } }
                        .position(x: x, y: y)
                        .onTapGesture { open(due) }
                    } else {
                        Circle()
                            .fill(i == 0 ? threadGreen : Color(white: 0.36))
                            .frame(width: i == 0 ? 9 : 4.6, height: i == 0 ? 9 : 4.6)
                            .position(x: x, y: y)
                    }
                    Text(dayNumber(today + i))
                        .font(.system(size: 10.5, weight: i == 0 || soon[i] != nil ? .bold : .medium))
                        .foregroundStyle(i == 0 ? threadGreen : soon[i] != nil ? Color.white : Color(white: 0.55))
                        .position(x: x, y: 35)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func dayNumber(_ day: Int) -> String {
        guard let month = data.months.last(where: { $0.first <= day }) else { return "" }
        return String(day - month.first + 1)
    }
}

struct CountBadge: View {
    let count: Int

    var body: some View {
        Text(String(count))
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Color.black)
            .frame(width: 13, height: 13)
            .background(Circle().fill(Color.white))
            .overlay(Circle().stroke(Color.black, lineWidth: 1.4))
            .offset(x: 2, y: 2)
    }
}

/// Le mois sur ses fils, comme sur l'iPhone : vert jusqu'à aujourd'hui, une pièce par jour de paiement. On balaie vers
/// la gauche pour voir les mois suivants, on touche une pièce pour l'ouvrir.
struct MonthPage: View {
    let data: WidgetData
    let today: Int
    let month: Int
    let open: ([Payment]) -> Void

    @State private var shown = 0
    @State private var drag: CGFloat = 0

    var body: some View {
        let months = data.months.filter { $0.index >= month }
        let at = min(shown, max(0, months.count - 1))
        GeometryReader { box in
            if months.indices.contains(at) {
                VStack(spacing: 2) {
                    HStack {
                        ForEach(Array(data.weekdays.enumerated()), id: \.offset) { _, day in
                            Text(day).frame(maxWidth: .infinity)
                        }
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    MonthThreads(data: data, today: today, month: months[at], open: open)
                        .id(at)
                        .offset(x: drag)
                        .transition(.opacity)
                }
                // La dernière colonne ne passe pas sous les points de défilement.
                .padding(.trailing, 9)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 14)
                        .onChanged { if abs($0.translation.width) > abs($0.translation.height) { drag = $0.translation.width * 0.6 } }
                        .onEnded { move in
                            let far = move.predictedEndTranslation.width
                            withAnimation(.snappy) {
                                if far < -box.size.width * 0.35 { shown = min(at + 1, months.count - 1) }
                                if far > box.size.width * 0.35 { shown = max(at - 1, 0) }
                                drag = 0
                            }
                        }
                )
                .accessibilityElement()
                .accessibilityLabel("\(months[at].title), \(months[at].total)")
                .accessibilityAdjustableAction { way in
                    shown = way == .increment ? min(at + 1, months.count - 1) : max(at - 1, 0)
                }
            }
        }
        .navigationTitle(months.indices.contains(at) ? months[at].title : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .bottomBar) {
                if months.indices.contains(at) {
                    Text(months[at].total)
                        .font(.system(size: 17, weight: .bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        }
        .onChange(of: month) { shown = 0 }
    }
}

struct MonthThreads: View {
    let data: WidgetData
    let today: Int
    let month: WatchMonth
    let open: ([Payment]) -> Void

    var body: some View {
        let lead = data.lead(month), days = data.byDay(month), count = month.days
        let rows = (lead + count + 6) / 7
        /// Les jours déjà passés, aujourd'hui compris.
        let done = max(0, min(count, today - month.first + 1))
        GeometryReader { box in
            let w = box.size.width, pitch = min(30, box.size.height / CGFloat(rows)), r = min(pitch * 0.43, w / 16)
            let at = { (d: Int) -> CGPoint in
                let i = lead + d - 1
                return CGPoint(x: w * (CGFloat(i % 7) + 0.5) / 7, y: pitch * (CGFloat(i / 7) + 0.5))
            }
            ZStack(alignment: .topLeading) {
                Canvas { canvas, _ in
                    for row in 0..<rows {
                        let first = max(1, row * 7 - lead + 1), last = min(count, row * 7 - lead + 7)
                        let y = pitch * (CGFloat(row) + 0.5)
                        // Le fil sort de l'écran là où la semaine continue.
                        let from = first == 1 ? at(1).x : 0, to = last == count ? at(count).x : w
                        let cut = done >= last ? to : done < first ? from : at(done).x
                        var past = Path(), ahead = Path()
                        past.move(to: CGPoint(x: from, y: y))
                        past.addLine(to: CGPoint(x: cut, y: y))
                        ahead.move(to: CGPoint(x: cut, y: y))
                        ahead.addLine(to: CGPoint(x: to, y: y))
                        canvas.stroke(ahead, with: .color(Color.white.opacity(0.22)), lineWidth: 1.4)
                        if cut > from { canvas.stroke(past, with: .color(threadGreen), lineWidth: 1.6) }
                    }
                    for d in 1...count where days[d] == nil {
                        let size: CGFloat = d == done && done < count ? 4.4 : 1.9
                        canvas.fill(
                            Path(ellipseIn: CGRect(origin: at(d), size: .zero).insetBy(dx: -size, dy: -size)),
                            with: .color(d <= done ? threadGreen : Color(white: 0.36))
                        )
                    }
                }
                ForEach(days.keys.sorted(), id: \.self) { d in
                    if let due = days[d], let first = due.first {
                        ZStack {
                            Circle().fill(Color.black).frame(width: r * 2 + 4, height: r * 2 + 4)
                            CoinView(payment: first, size: r * 2).opacity(d < done ? 0.45 : 1)
                            if d == done {
                                Circle().strokeBorder(threadGreen, lineWidth: 1.6).frame(width: r * 2 + 4, height: r * 2 + 4)
                            }
                        }
                        .overlay(alignment: .bottomTrailing) { if due.count > 1 { CountBadge(count: due.count) } }
                        .position(at(d))
                        .onTapGesture { open(due) }
                    }
                }
            }
        }
    }
}

/// Les prochains paiements, l'un sous l'autre.
struct NextPage: View {
    let data: WidgetData
    let today: Int

    var body: some View {
        List {
            ForEach(data.next(today, count: 25)) { payment in
                NavigationLink(value: Place.payment(payment)) {
                    PaymentRow(data: data, today: today, payment: payment, price: false)
                }
            }
        }
        .navigationTitle(data.text("next"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Plusieurs paiements le même jour.
struct DayPage: View {
    let data: WidgetData
    let today: Int
    let payments: [Payment]

    var body: some View {
        List(payments) { payment in
            NavigationLink(value: Place.payment(payment)) {
                PaymentRow(data: data, today: today, payment: payment, price: false)
            }
        }
        .navigationTitle(payments.first?.date ?? "")
    }
}

/// Une ligne : la pièce, le nom, quand, et le prix (à droite, ou avec la date quand la place manque).
struct PaymentRow: View {
    let data: WidgetData
    let today: Int
    let payment: Payment
    let price: Bool

    var body: some View {
        if price {
            // Le prix à droite s'il y a la place, sinon avec la date.
            ViewThatFits(in: .horizontal) {
                row(price: true)
                row(price: false)
            }
        } else {
            row(price: false)
        }
    }

    private func row(price: Bool) -> some View {
        HStack(spacing: 8) {
            CoinView(payment: payment, size: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(payment.name)
                    .font(.system(size: 16, weight: .semibold))
                    .lineLimit(1)
                Text(price ? data.when(payment, today) : "\(payment.price), \(data.when(payment, today))")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if price {
                Text(payment.price)
                    .font(.system(size: 14, weight: .medium))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// La fiche d'un paiement, sur la couleur de sa marque.
struct PaymentPage: View {
    let data: WidgetData
    let today: Int
    let payment: Payment

    var body: some View {
        let on = Color(hex: payment.on)
        ScrollView {
            VStack(spacing: 2) {
                CoinView(payment: payment, size: 64)
                Text(payment.name)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 5)
                Text(payment.price)
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-1)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(data.when(payment, today))
                    .font(.system(size: 15, weight: .medium))
                    .opacity(0.85)
                VStack(spacing: 7) {
                    fact(data.text("date"), payment.date)
                    fact(data.text("cycle"), payment.cycle)
                }
                .padding(.top, 16)
            }
            .padding(.horizontal, 10)
            .foregroundStyle(on)
            .frame(maxWidth: .infinity)
        }
        .containerBackground(Color(hex: payment.brand).gradient, for: .navigation)
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.system(size: 12)).opacity(0.8)
            Text(value).font(.system(size: 15, weight: .medium))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Rien à montrer : la montre n'a pas encore de fiche, ou il n'y a pas d'abonnement.
struct NoteScreen: View {
    let text: String

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Rectangle().fill(threadGreen).frame(height: 1.8)
                Circle().fill(Color.black).frame(width: 52, height: 52)
                Circle().fill(Color.white).frame(width: 46, height: 46)
            }
            Text(text)
                .font(.system(size: 15, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#if targetEnvironment(simulator)
/// Les complications l'une sous l'autre, pour les regarder sans composer un cadran.
struct FacePreview: View {
    let data: WidgetData
    let today: Int
    let month: Int

    var body: some View {
        VStack(spacing: 12) {
            ComplicationView(data: data, today: today, month: month, family: .accessoryInline)
                .font(.system(size: 13, weight: .medium))
            ComplicationView(data: data, today: today, month: month, family: .accessoryRectangular).frame(height: 60)
            HStack(spacing: 20) {
                ComplicationView(data: data, today: today, month: month, family: .accessoryCircular)
                    .frame(width: 50, height: 50)
                ComplicationView(data: WidgetData(text: "{\"t\":{},\"pro\":false}"), today: today, month: month, family: .accessoryCircular)
                    .frame(width: 50, height: 50)
            }
        }
        .padding(8)
    }
}
#endif
