import 'package:material_ui/material_ui.dart';

import 'amount.dart';
import 'cards.dart';
import 'design.dart';
import 'l10n.dart';
import 'model.dart';
import 'pickers.dart';
import 'rows.dart';
import 'store.dart';
import 'widgets.dart';

/// Tous les abonnements : par date, par prix ou par nom, pour une carte ou pour toutes, puis ceux qu'on a
/// résiliés et ce qu'ils ne coûtent plus.
class AllTab extends StatefulWidget {
  const AllTab({super.key, required this.store});

  final AppStore store;

  @override
  State<AllTab> createState() => _AllTabState();
}

class _AllTabState extends State<AllTab> {
  AppStore get store => widget.store;
  PayCard? _card;

  static String _sortLabel(SortMode mode) => switch (mode) {
    SortMode.date => tr('Next first', 'Prochains'),
    SortMode.price => tr('Price', 'Prix'),
    SortMode.name => tr('Name', 'Nom'),
  };

  @override
  Widget build(BuildContext context) {
    final cards = store.cards;
    if (_card != null && !cards.contains(_card)) _card = null;
    final subs = [
      for (final s in store.subs)
        if (_card == null || s.card == _card) s,
    ];
    switch (store.sort) {
      case SortMode.date:
        subs.sort((a, b) => a.nextFrom(store.today).compareTo(b.nextFrom(store.today)));
      case SortMode.price:
        subs.sort((a, b) => b.centsPerMonth.compareTo(a.centsPerMonth));
      case SortMode.name:
        subs.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    final perMonth = subs.fold(0.0, (sum, s) => sum + s.centsPerMonth).round();
    final cuts = store.cuts.reversed.toList();
    return ListView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 110),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 6, D.margin, 0),
          child: Semantics(
            header: true,
            child: Text(
              tr('All ${subscriptions(subs.length)}', 'Vos ${subscriptions(subs.length)}'),
              style: inter(22, medium, D.caption, spacing: -0.6),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 6, D.margin, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: LayoutBuilder(
                  builder: (context, box) => BigAmount(cents: perMonth, money: store.money, maxWidth: box.maxWidth),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 10, bottom: 11),
                child: Text(tr('a month', 'par mois'), style: inter(18, medium, D.caption, spacing: -0.3)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: D.margin),
          child: Row(
            spacing: 8,
            children: [
              for (final mode in SortMode.values)
                Choice(_sortLabel(mode), selected: mode == store.sort, onTap: () => store.setSort(mode)),
              if (cards.isNotEmpty) Container(width: 1, height: 22, color: D.line),
              for (final card in cards)
                Choice(
                  card.short,
                  leading: CardMark(card.brand, width: 22),
                  selected: card == _card,
                  onTap: () => setState(() => _card = card == _card ? null : card),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final sub in subs)
          SubRow(
            key: ValueKey(sub.id),
            store: store,
            sub: sub,
            line: sub.paysAfter(store.today)
                ? '${cycleLabel(sub.unit, sub.every)}, ${inDays(sub.nextFrom(store.today), store.today)}'
                : tr('No more payments', 'Plus de paiement'),
          ),
        if (subs.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(D.margin, 8, D.margin, 0),
            child: Text(
              tr('Nothing here yet. Tap + to add one.', 'Rien ici pour l’instant. Touchez + pour en ajouter un.'),
              style: inter(15, regular, D.caption),
            ),
          ),
        if (store.hasExamples) ExamplesNote(onRemove: store.removeExamples),
        if (cuts.isNotEmpty) ...[
          const SizedBox(height: 26),
          SectionTitle(tr('Cancelled', 'Résiliés')),
          Padding(
            padding: const EdgeInsets.fromLTRB(D.margin, 4, D.margin, 6),
            child: Text(
              tr(
                'You save ${store.money.brief(store.savedPerYear)} a year',
                'Vous économisez ${store.money.brief(store.savedPerYear)} par an',
              ),
              style: inter(14.5, medium, D.green),
            ),
          ),
          for (final sub in cuts)
            SubRow(
              key: ValueKey('cut-${sub.id}'),
              store: store,
              sub: sub,
              faded: true,
              line: tr('Since ${dayMonthYear(sub.ended!)}', 'Depuis le ${dayMonthYear(sub.ended!)}'),
            ),
        ],
      ],
    );
  }
}
