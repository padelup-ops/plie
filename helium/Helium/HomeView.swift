import SwiftUI

// L'accueil : le sachet du jour. La prochaine pilule est dans la poche ; on la tire vers soi (ou on la maintient) pour la prendre.

struct HomeView: View {
    @Environment(Store.self) private var store
    @Environment(Stage.self) private var stage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @Binding var sheet: Sheet?
    var size: CGSize
    var insets: EdgeInsets
    var camera: CGRect?
    /// Sur un écran large, la journée est déjà à côté.
    var alone = true

    private var geo: Geo { Geo(size: size, top: insets.top, bottom: insets.bottom, leading: insets.leading, trailing: insets.trailing, camera: camera) }
    private var doses: [Dose] { store.doses(stage.day) }
    private var next: Dose? { doses.first { $0.status == .pending } }
    private var opened: Bool { stage.detail != nil && !stage.closing }
    private var today: Bool { stage.day == Day.today }

    var body: some View {
        let geo = geo
        let doses = doses
        ZStack(alignment: .topLeading) {
            Look.paper
            table(geo, doses)
                .contentShape(Rectangle())
                .gesture(finger)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(doses))
                .accessibilityAddTraits(.isImage)
                .accessibilityActions { actions(doses) }
            if store.treatments.isEmpty && doses.isEmpty { welcome(geo) } else { controls(geo, doses) }
            above
            if stage.menu, let d = next {
                Color.black.opacity(0.001).onTapGesture { close() }.accessibilityHidden(true)
                LaterMenu(dose: d) { delay in later(d, delay) }
                    .fixedSize()
                    .frame(width: geo.side.x + 36.8, height: geo.side.y + 34, alignment: .bottomTrailing)
                    .transition(.scale(scale: 0.25, anchor: UnitPoint(x: 0.9, y: 0.97)).combined(with: .opacity))
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .onAppear {
            stage.calm = reduceMotion
            stage.layout(geo)
            stage.sync(doses)
            stage.settleNow()
        }
        // Plier, déplier, tourner ou changer la taille de la fenêtre : la scène suit.
        .onChange(of: geo) { _, new in
            stage.layout(new)
            stage.sync(doses)
        }
        .onChange(of: reduceMotion) { _, new in stage.calm = new }
        .onChange(of: doses) { old, new in stage.sync(new, drop: old.first?.day != new.first?.day && !old.isEmpty) }
        .task(id: store.undoable?.dose.id) {
            guard store.undoable != nil else { return }
            try? await Task.sleep(for: .seconds(6.5))
            // Quand tout est pris, le bouton d'annulation reste.
            if !Task.isCancelled, store.doses(Day.today).contains(where: { $0.status == .pending }) {
                withAnimation(.smooth(duration: 0.3)) { store.forgetUndo() }
            }
        }
    }

    // MARK: La table : sachet, billes, pilules

    private func table(_ geo: Geo, _ doses: [Dose]) -> some View {
        let title = Show.weekday(stage.day)
        let badge = badgeText(doses)
        let parts = stage.composition
        return TimelineView(.animation(minimumInterval: nil, paused: !stage.awake)) { time in
            let s = stage.frame(time.date)
            ZStack(alignment: .topLeading) {
                pouch(s, gloss: false)
                if s.open < 0.5 {
                    HStack(spacing: 11) {
                        Text(title)
                            .font(.system(size: 36, weight: .medium)).tracking(-1.1)
                            .foregroundStyle(Color(white: 0.385))
                            .shadow(color: .white, radius: 0, y: 1)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        PouchBadge(text: badge).fixedSize()
                    }
                    .frame(width: geo.pouch.width - 48, height: 44, alignment: .leading)
                    .offset(x: geo.pouch.minX + 25, y: s.frame.minY + 69)
                    .opacity(1 - smooth(0.02, 0.28, s.open))
                }
                if stage.detail != nil {
                    beads(s.beads, s.beadRadius * 1.08)
                    pouch(s, gloss: true).opacity(smooth(0.5, 1, s.open))
                    lines(s, parts)
                    rows(geo, s, parts)
                }
                ForEach(s.sprites) { FloatingPill(sprite: $0) }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .id(stage.screen)
    }

    /// Devant les boutons : les pilules en vol et les bouts de film arrachés.
    private var above: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !stage.awake)) { _ in
            let f = stage.front
            ZStack(alignment: .topLeading) {
                Splinters(bits: f.bits, centered: false)
                ForEach(f.sprites) { FloatingPill(sprite: $0) }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .id(stage.screen)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func pouch(_ s: Picture, gloss: Bool) -> some View {
        Rectangle()
            .fill(.white)
            .frame(width: size.width, height: size.height)
            .colorEffect(ShaderLibrary.pouch(
                .float(1 / displayScale),
                .float4(s.frame.minX, s.frame.minY, s.frame.width, s.frame.height),
                .float4(s.pocket, s.columns, s.gap, s.corner),
                .float4(s.tear.x, s.tear.y, s.tearAmount, s.tearRadius),
                .float4(s.pull.x, s.pull.y, s.shock, 0),
                .float(gloss ? 1 : 0),
                .float(s.seal),
                .floatArray(s.pills.isEmpty ? [0] : s.pills),
                .image(Image("Folds"))))
    }

    private func beads(_ spots: [Picture.Spot], _ r: Double) -> some View {
        Canvas { context, _ in
            let images = BeadLook.images.map { context.resolve(Image(uiImage: $0)) }
            for b in spots {
                context.draw(images[b.column % images.count], in: CGRect(x: b.x - r, y: b.y - r, width: 2 * r, height: 2 * r))
            }
            stage.drawn = spots.count
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }

    /// Le trait des sachets et ce qu'il vaut.
    private func lines(_ s: Picture, _ c: Composition) -> some View {
        let r = stage.sachets
        let n = Double(max(c.parts.count, 1))
        let w = (r.width - stage.gap * (n - 1)) / n
        return ZStack(alignment: .topLeading) {
            if c.usesReference || c.parts.count > 1 {
                ForEach(0..<c.parts.count, id: \.self) { i in
                    Rectangle().fill(Color(white: 0.72)).frame(width: w - 8, height: 1)
                        .offset(x: r.minX + Double(i) * (w + stage.gap) + 4, y: stage.lineY)
                }
                Text(c.line)
                    .font(.system(size: 12.5)).foregroundStyle(Look.grey)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: w - 12, height: 16)
                    .offset(x: r.maxX - w + 6, y: stage.lineY - 19)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .opacity(smooth(0.86, 1, s.open))
    }

    /// Une ligne de la composition, avec le pourcentage du moment.
    private struct Row: Identifiable, Equatable { var id: Int; var name: String; var amount: String; var percent: String? }

    private func rows(_ geo: Geo, _ s: Picture, _ c: Composition) -> some View {
        let list = c.parts.indices.map { i in
            Row(id: i, name: c.parts[i].name, amount: c.parts[i].amount,
                percent: c.parts[i].percent == nil ? nil : Show.percent(s.percents.count == c.parts.count ? s.percents[i] : 0))
        }
        return VStack(spacing: 0) {
            ForEach(list) { row in
                HStack(spacing: 10) {
                    BeadDot(index: row.id, size: 12.5)
                    Text(row.name).foregroundStyle(Look.ink)
                    Spacer(minLength: 8)
                    Text(row.amount).foregroundStyle(Look.grey)
                    if let percent = row.percent {
                        Text(percent)
                            .fontWeight(.medium).monospacedDigit().foregroundStyle(Look.ink)
                            .frame(minWidth: 52, alignment: .trailing)
                    }
                }
                .font(.system(size: 17)).tracking(-0.2)
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(height: geo.rowH - 1)
                if row.id < list.count - 1 { Rectangle().fill(Look.hair).frame(height: 1).padding(.leading, 23) }
            }
        }
        .frame(width: stage.sachets.width)
        .offset(x: stage.sachets.minX, y: stage.sachets.maxY + geo.rowsGap + (1 - s.open) * 40)
        .opacity(smooth(0.45, 0.9, s.open))
    }

    // MARK: Boutons et textes

    @ViewBuilder private func controls(_ geo: Geo, _ doses: [Dose]) -> some View {
        let ring = opened ? geo.checkOpen : geo.check, round = opened ? geo.sideOpen : geo.side
        let name = opened ? geo.title : geo.name, width = opened ? geo.titleWidth : geo.nameWidth
        let shown = stage.detail ?? next
        TimelineView(.periodic(from: .now, by: 20)) { _ in
            ZStack(alignment: .topLeading) {
                // Le nom
                Text(heading(shown, doses))
                    .modifier(GrowingFont(size: opened ? 37 : 28))
                    .foregroundStyle(Look.ink)
                    .lineLimit(1).minimumScaleFactor(0.45)
                    .frame(width: width)
                    .id("nom" + (shown?.id ?? "fin"))
                    .transition(.opacity)
                    .position(name)
                // La note, dans la composition seulement
                if opened, let note = stage.detail?.treatment.note, !note.isEmpty {
                    Text(note)
                        .font(.system(size: 17)).foregroundStyle(Look.grey)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: geo.titleWidth)
                        .position(x: geo.title.x, y: geo.title.y + 33)
                        .transition(.opacity)
                }
                // L'heure
                Text(subtitle(shown, doses))
                    .font(.system(size: 17)).foregroundStyle(Look.grey)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: width)
                    .id("heure" + (shown?.id ?? "fin") + "\(shown?.minutes ?? 0)")
                    .transition(.opacity)
                    .position(x: name.x, y: opened ? geo.captionY : geo.name.y + 32)
                if !store.settings.tookOnce && next != nil && today {
                    Text(L("Tirez la pilule vers vous pour la prendre"))
                        .font(.system(size: 13)).foregroundStyle(Color(white: 0.62))
                        .frame(width: geo.nameWidth)
                        .position(x: geo.name.x, y: geo.name.y + 57)
                        .opacity(opened ? 0 : 1)
                }
                if today && next == nil && !doses.isEmpty {
                    Text(L("Glissez vers le haut pour voir demain"))
                        .font(.system(size: 13)).foregroundStyle(Color(white: 0.62))
                        .frame(width: geo.nameWidth)
                        .position(x: geo.name.x, y: geo.name.y + 57)
                }
            }
        }
        .allowsHitTesting(false)
        .animation(.smooth(duration: 0.55), value: opened)
        .animation(.smooth(duration: 0.3), value: shown?.id)

        ZStack(alignment: .topLeading) {
            Button { sheet = .day } label: {
                ZStack {
                    Circle().fill(Look.button)
                    DayRing(store.doses(Day.today), hidden: stage.flying, size: 64, line: 4.2)
                    Image(systemName: "checkmark").font(.system(size: 18, weight: .medium)).foregroundStyle(Look.ink)
                    arrival
                }
                .frame(width: 64, height: 64)
                .contentShape(Circle())
            }
            .buttonStyle(Press())
            .accessibilityLabel(L("La journée et la semaine"))
            .position(ring)
            .allowsHitTesting(alone)                // sur un écran large, la journée est déjà affichée à côté

            if let icon = sideIcon {
                RoundButton(icon: icon.0, label: icon.1) { side() }
                    .position(round)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
            if stage.settled, let d = stage.detail { actionButton(d).position(x: geo.title.x, y: geo.actionY).transition(.scale(scale: 0.3).combined(with: .opacity)) }
            if opened, stage.composition.parts.isEmpty { blank(geo) }
        }
        .animation(.smooth(duration: 0.55), value: opened)
        .animation(.smooth(duration: 0.3), value: sideIcon?.0)
    }

    @ViewBuilder private func actionButton(_ d: Dose) -> some View {
        if d.day == Day.today && d.status == .pending {
            Button(L("Prendre")) { stage.closeDetail(taking: true) }
                .buttonStyle(BlackCapsule(width: min(geo.sideOpen.x - geo.checkOpen.x - 92, 220)))
        } else {
            Button(L("Modifier")) { edit(d.treatment) }
                .buttonStyle(BlackCapsule())
        }
    }

    /// Aucun composant saisi : on propose de recopier l'étiquette.
    private func blank(_ geo: Geo) -> some View {
        VStack(spacing: 8) {
            Text(L("Composition non renseignée")).font(.system(size: 17, weight: .semibold)).foregroundStyle(Look.ink)
            Text(L("Recopiez l’étiquette pour voir ce qu’il y a dedans.")).font(.system(size: 15)).foregroundStyle(Look.grey)
            Button(L("Ajouter la composition")) { if let d = stage.detail { edit(d.treatment) } }
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Look.ink)
                .padding(.horizontal, 18).frame(height: 42)
                .background(Capsule().fill(.white).shadow(color: .black.opacity(0.10), radius: 6, y: 2))
                .buttonStyle(Press())
                .padding(.top, 8)
        }
        .multilineTextAlignment(.center)
        .frame(width: geo.sachets.width - 50)
        .position(x: geo.sachets.midX, y: geo.sachets.midY)
        .transition(.opacity)
    }

    /// La pilule se brise sur l'anneau, puis le « +1 » en sort et rend sa place à la coche.
    private var arrival: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !stage.awake)) { _ in
            if let l = stage.landing {
                ZStack {
                    if let p = l.sprite {
                        PillView(shape: p.shape, tint: p.c1, tint2: p.c2, radius: p.radius, axes: p.axes, open: p.open).opacity(p.alpha)
                    }
                    Splinters(bits: l.bits, centered: true).frame(width: 170, height: 170)
                    if let b = l.coin { coin(b) }
                }
            }
        }
        .id(stage.screen)
        .frame(width: 64, height: 64)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func coin(_ b: Badge) -> some View {
        let half = (b.tint2 ?? b.tint).color, ink = b.tint.dark && b.tint2 == nil ? Color.white : Color(white: 0.12)
        return ZStack {
            Circle()
                .fill(LinearGradient(stops: [.init(color: b.tint.color, location: 0.5), .init(color: half, location: 0.5)], startPoint: .leading, endPoint: .trailing)
                    .shadow(.inner(color: .black.opacity(0.14), radius: 5, y: -3)).shadow(.inner(color: .white.opacity(0.75), radius: 3, y: 2)))
            Text("+1").font(.system(size: 34, weight: .bold, design: .rounded)).foregroundStyle(ink).opacity(b.text)
            Image(systemName: "checkmark").font(.system(size: 30, weight: .medium)).foregroundStyle(ink).opacity(b.check)
        }
        .frame(width: 98, height: 98)
        .shadow(color: .black.opacity(0.10), radius: 8, y: 4)
        .scaleEffect(b.scale)
        .opacity(b.alpha)
        .offset(y: -6 * b.text)
    }

    // MARK: Premier lancement

    private func welcome(_ geo: Geo) -> some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 10) {
                Text(L("Un sachet par jour")).font(.system(size: 26, weight: .semibold)).tracking(-0.5).foregroundStyle(Look.ink)
                Text(L("Ajoutez ce que vous prenez : chaque prise tombera ici, à son heure.")).font(.system(size: 17)).foregroundStyle(Look.grey)
                Text(L("Hélium est un aide-mémoire. Il ne donne pas de conseil médical.")).font(.system(size: 13)).foregroundStyle(Color(white: 0.55)).padding(.top, 12)
            }
            .multilineTextAlignment(.center)
            .frame(width: geo.pouch.width - 84)
            // Au milieu du sachet, mais toujours sous le jour : sur un écran court, le sachet l'est aussi.
            .position(x: geo.pouch.midX, y: geo.pouch.minY + max(geo.pouch.height * 0.46, 219))
            Button(L("Ajouter un traitement")) { sheet = .edit(nil) }
                .buttonStyle(BlackCapsule(height: 58))
                .position(x: geo.name.x, y: geo.name.y - 6)
            Button(L("Essayer avec un exemple")) { store.replace(Samples.book(today: Day.today)) }
                .font(.system(size: 16, weight: .medium)).foregroundStyle(Look.grey)
                .position(x: geo.name.x, y: geo.name.y + 48)
        }
    }

    // MARK: Ce qui est écrit

    private func badgeText(_ doses: [Dose]) -> String {
        let left = doses.filter { $0.status == .pending }
        if store.treatments.isEmpty && doses.isEmpty { return Show.date(stage.day) }
        if doses.isEmpty { return today ? L("Rien aujourd’hui") : L("Rien ce jour-là") }
        guard let first = left.first else { return L("Tout est pris") }
        return today ? LF("%d à prendre", left.count) : LF("Dès %@", Show.time(first.minutes))
    }

    private func heading(_ d: Dose?, _ doses: [Dose]) -> String {
        if let d { return d.treatment.name + (d.time.count > 1 ? " ×\(d.time.count)" : "") }
        return doses.isEmpty ? (today ? L("Rien aujourd’hui") : L("Rien ce jour-là")) : L("Tout est pris")
    }

    private func subtitle(_ d: Dose?, _ doses: [Dose]) -> String {
        if let d { return Planner.caption(d, now: Clock.now) }
        guard let n = Planner.next(store.book, after: stage.day) else { return L("Aucune autre prise prévue") }
        if n.day == Day.add(Day.today, 1) { return LF("%@ demain, %@", n.treatment.name, Show.time(n.minutes)) }
        return LF("%@ %@, %@", n.treatment.name, Lang.current == .fr ? Show.weekday(n.day).lowercased() : Show.weekday(n.day), Show.time(n.minutes))
    }

    private func spoken(_ doses: [Dose]) -> String {
        var s = Show.weekday(stage.day) + ", " + badgeText(doses)
        if let n = next { s += ". " + LF("Prise suivante : %@", n.treatment.name + ", " + Planner.caption(n, now: Clock.now)) }
        return s
    }

    @ViewBuilder private func actions(_ doses: [Dose]) -> some View {
        if let n = next, stage.detail == nil {
            if today { Button(L("Prendre")) { stage.pop(n.id) } }
            Button(L("Voir la composition")) { open(n.id) }
        }
        if stage.detail == nil { Button(L("Demain")) { stage.go(to: Day.add(stage.day, 1)) } }
    }

    // MARK: Gestes

    private var finger: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { stage.touchChanged($0.location, start: $0.startLocation) }
            .onEnded { v in if let id = stage.touchEnded(v.velocity.height) { open(id) } }
    }

    private func open(_ id: String) {
        guard let d = store.dose(id) else { return }
        stage.openDetail(id, Composition(d.treatment.components, store.settings.reference))
    }

    private func edit(_ t: Treatment) {
        stage.closeDetail(taking: false)
        sheet = .edit(t.id)
    }

    /// Le bouton de droite : fermer, annuler, revenir à aujourd'hui ou reporter.
    private var sideIcon: (String, String)? {
        if opened { return ("xmark", L("Fermer")) }
        if !today { return ("arrow.uturn.backward", L("Aujourd’hui")) }
        if store.undoable != nil { return ("arrow.uturn.backward", L("Annuler")) }
        return next == nil ? nil : ("clock", L("Reporter"))
    }

    private func side() {
        if opened { stage.closeDetail(taking: false); return }
        if !today { stage.go(to: Day.today); return }
        if let u = store.undoable {
            stage.bringBack(u.dose)
            withAnimation(.smooth(duration: 0.3)) { _ = store.undo() }
            Feel.press(0.7)
            return
        }
        Feel.press(0.6)
        withAnimation(.spring(duration: 0.42, bounce: 0.22)) { stage.menu.toggle() }
    }

    private func close() { withAnimation(.spring(duration: 0.3)) { stage.menu = false } }

    private func later(_ d: Dose, _ delay: Int?) {
        close()
        Feel.press(0.7)
        withAnimation(.smooth(duration: 0.3)) {
            if let delay { store.move(d, to: Planner.later(d, delay, now: Clock.now)) } else { store.skip(d) }
        }
    }
}

extension PillTint {
    /// Un texte blanc s'y lit-il mieux qu'un texte noir ?
    var dark: Bool { [.red, .purple, .blue, .brown, .slate].contains(self) }
}

/// « Pas aujourd'hui » ou plus tard, sur un verre dépoli.
struct LaterMenu: View {
    var dose: Dose
    var pick: (Int?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { pick(nil) } label: { line(L("Pas aujourd’hui"), nil) }
            Rectangle().fill(.black.opacity(0.10)).frame(height: 1).padding(.vertical, 5)
            Button { pick(240) } label: { line(L("4 heures plus tard"), 240) }
            Button { pick(60) } label: { line(L("1 heure plus tard"), 60) }
            Button { pick(30) } label: { line(L("30 minutes plus tard"), 30) }
        }
        .buttonStyle(Press())
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .frame(minWidth: 250, alignment: .leading)
        .fixedSize()
        .background {
            RoundedRectangle(cornerRadius: 36, style: .continuous).fill(.ultraThinMaterial)
            RoundedRectangle(cornerRadius: 36, style: .continuous).fill(.white.opacity(0.35))
            RoundedRectangle(cornerRadius: 36, style: .continuous).strokeBorder(.white.opacity(0.9), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.16), radius: 26, y: 10)
        .environment(\.colorScheme, .light)
    }

    private func line(_ title: String, _ delay: Int?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 17, weight: .medium)).foregroundStyle(Look.ink)
            if let delay {
                Text(Show.time(Planner.later(dose, delay, now: Clock.now))).font(.system(size: 14)).foregroundStyle(Look.grey)
            }
        }
        .frame(minWidth: 200, minHeight: delay == nil ? 44 : 54, alignment: .leading)
        .contentShape(Rectangle())
    }
}
