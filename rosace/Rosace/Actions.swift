import SwiftUI

// L'appui long sur un élément : modifier, cocher, reporter, dupliquer, masquer, supprimer. Au doigt, c'est le menu du
// système ; avec le pointeur du pavé virtuel, qui ne peut pas l'ouvrir, les mêmes choix montent du bas.

/// L'élément visé, et le jour dont on parle s'il se répète.
struct ItemRef: Equatable {
    let id: UUID
    var day: Date?
    /// Vrai dans le calendrier : la ligne est celle de ce jour-là. Faux dans une liste sans calendrier (tâches, échéances) :
    /// cocher concerne la prochaine fois.
    var exact = false

    init(_ occ: Occ) {
        id = occ.item.id
        day = occ.day
        exact = true
    }

    init(_ item: Item, day: Date? = nil) {
        id = item.id
        self.day = day
    }
}

struct ItemAction: Identifiable {
    let icon: String
    let title: String
    var red = false
    /// Une suppression se confirme : ses choix viennent au second toucher.
    var choices: [ItemAction] = []
    var run: () -> Void = {}

    var id: String { title }
}

enum ItemActions {
    static func list(_ ref: ItemRef, _ ui: UI, _ store: Store) -> [ItemAction] {
        guard let item = store.item(ref.id) else { return [] }
        let repeats = item.repeatRule != .none
        let turn = repeats ? ref.day ?? store.dueDay(item) ?? Planner.next(of: item, from: Cal.today) : nil
        let occ = ref.exact ? ref.day.map { Occ(item: item, day: $0, first: true) } : nil
        let done = occ?.done ?? store.finished(item)

        /// Le détail ouvert garderait l'ancienne version, et l'écrirait par-dessus : on le referme d'abord.
        func change(_ work: @escaping () -> Void) {
            if ui.draft?.id == ref.id { ui.leave(work) } else { work() }
        }

        var list = [ItemAction(icon: "pencil", title: L("Modifier")) { ui.open(item, day: ref.day) }]

        if item.kind == .todo || item.kind == .deadline || done {
            list.append(ItemAction(icon: done ? "arrow.uturn.backward.circle" : "checkmark.circle",
                                   title: done ? L("Remettre à faire") : L("Marquer comme fait")) {
                change {
                    ui.toggleDone(occ?.id ?? ref.id.uuidString, done: done) {
                        if let occ { store.setDone(occ, !done) } else { store.setDone(ref.id, !done) }
                        if item.kind == .deadline, !done { ui.say(L("Marqué comme fait")) }
                    }
                }
            })
        }
        if item.tentative {
            list.append(ItemAction(icon: "checkmark.seal", title: L("Confirmer")) {
                change {
                    Haptic.done()
                    Sound.done.play()
                    store.confirm(ref.id)
                    ui.say(L("Confirmé"))
                }
            })
        }
        let tomorrow = Cal.addDays(Cal.today, 1)
        if item.kind == .todo, !repeats, !done, !(item.start.map { Cal.sameDay($0, tomorrow) } ?? false) {
            list.append(ItemAction(icon: "arrow.turn.up.right", title: L("Reporter à demain")) {
                change {
                    guard var copy = store.item(ref.id) else { return }
                    if let start = copy.start {
                        let days = Cal.daysBetween(Cal.startOfDay(start), tomorrow)
                        copy.start = Cal.addDays(start, days)
                        copy.end = copy.end.map { Cal.addDays($0, days) }
                    } else {
                        copy.start = tomorrow
                        copy.allDay = true
                    }
                    withAnimation(.easeOut(duration: 0.25)) { store.upsert(copy) }
                    ui.say(L("Reporté à demain"))
                }
            })
        }
        list.append(ItemAction(icon: "plus.square.on.square", title: L("Dupliquer")) { duplicate(item, ui) })
        list.append(ItemAction(icon: item.hidden ? "eye" : "eye.slash", title: item.hidden ? L("Afficher de nouveau") : L("Masquer")) {
            change {
                withAnimation(.easeOut(duration: 0.25)) { store.setHidden([ref.id.uuidString], !item.hidden) }
                ui.say(item.hidden ? L("De nouveau visible") : L("Masqué"))
            }
        })

        var removal: [ItemAction] = []
        if let turn {
            // Un rendez-vous qui passe minuit se retire en entier : on nomme le jour où il commence.
            let first = Planner.begin(of: item, at: turn)
            removal.append(ItemAction(icon: "calendar.badge.minus", title: L("Retirer seulement ce jour") + " · " + Fmt.shortDate(first)) {
                change {
                    withAnimation(.easeOut(duration: 0.25)) { store.skip(ref.id, turn) }
                    ui.say(L("Retiré ce jour-là"))
                }
            })
        }
        removal.append(ItemAction(icon: "trash", title: turn == nil ? L("Confirmer la suppression") : L("Supprimer toute la série"), red: true) {
            if ui.draft?.id == ref.id { ui.closeEditor() }
            withAnimation(.easeOut(duration: 0.25)) { store.delete(Set([ref.id])) }
            ui.say(item.phone == nil || item.phone?.gone == true ? L("Supprimé") : L("Retiré de Rosace, gardé dans le calendrier"))
        })
        list.append(ItemAction(icon: "trash", title: L("Supprimer"), red: true, choices: removal))
        return list
    }

    /// Le double s'ouvre comme un nouvel élément : on change ce que l'on veut, puis on l'enregistre.
    private static func duplicate(_ item: Item, _ ui: UI) {
        if item.kind == .deadline, !Pass.shared.owned {
            ui.need(.deadlines) { duplicate(item, ui) }
            return
        }
        ui.leave {
            var copy = item
            copy.id = UUID()
            copy.phone = nil
            copy.done = false
            copy.doneDays = []
            copy.skipDays = []
            copy.hidden = false
            copy.created = Clock.now
            copy.modified = Clock.now
            // Chaque élément a ses propres fichiers : en supprimer un n'efface pas les images de l'autre.
            copy.images = Pass.shared.owned ? item.images.compactMap { ImageStore.copy($0) } : []
            ui.present(copy, isNew: true)
        }
    }
}

// MARK: - Au doigt

private struct ItemMenu: ViewModifier {
    let ref: ItemRef
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    func body(content: Content) -> some View {
        content
            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contextMenu {
                // Pendant une sélection, la barre du bas fait déjà tout cela.
                if !ui.selecting {
                    ForEach(ItemActions.list(ref, ui, store)) { action in
                        if action.choices.isEmpty {
                            button(action)
                        } else {
                            Menu {
                                ForEach(action.choices) { button($0) }
                            } label: {
                                SwiftUI.Label(action.title, systemImage: action.icon)
                            }
                        }
                    }
                }
            }
    }

    private func button(_ action: ItemAction) -> some View {
        Button(role: action.red ? .destructive : nil) { action.run() } label: {
            SwiftUI.Label(action.title, systemImage: action.icon)
        }
    }
}

extension View {
    /// Un appui long sur cette ligne propose ce que l'on peut faire de l'élément.
    func itemMenu(_ ref: ItemRef) -> some View { modifier(ItemMenu(ref: ref)) }
}

// MARK: - Au pavé virtuel

struct ActionsPopup: View {
    let ref: ItemRef
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    /// Le choix qui attend une confirmation.
    @State private var asked: String?

    var body: some View {
        let list = ItemActions.list(ref, ui, store)
        VStack(spacing: 0) {
            PopupTitle(text: store.item(ref.id).map { ItemText.title($0) } ?? "")
            FitScroller(taken: ui.padHeight) {
                VStack(spacing: 0) {
                    ForEach(list) { action in
                        if action.choices.isEmpty {
                            row(action) { finish(action) }
                        } else if asked == action.id {
                            ForEach(action.choices) { choice in row(choice) { finish(choice) } }
                        } else {
                            row(action) { asked = action.id }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .card()
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
            }
        }
    }

    private func finish(_ action: ItemAction) {
        ui.popup = nil
        action.run()
    }

    private func row(_ action: ItemAction, _ run: @escaping () -> Void) -> some View {
        Tap(run) {
            HStack(spacing: 10) {
                Image(systemName: action.icon).font(.system(size: 17)).frame(width: 24)
                Text(action.title).font(Theme.font(15, .medium)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(action.red ? Theme.red : Theme.ink)
            .frame(minHeight: 48)
        }
    }
}
