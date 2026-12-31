import 'package:material_ui/material_ui.dart';

import 'amount.dart';
import 'book.dart';
import 'design.dart';
import 'find_page.dart';
import 'l10n.dart';
import 'model.dart';
import 'rows.dart';
import 'store.dart';
import 'widgets.dart';

/// Le premier onglet d'un livre ouvert : ce qui arrive dans le mois que montre le calendrier d'à côté.
class NextTab extends StatelessWidget {
  const NextTab({super.key, required this.store, required this.desk});

  final AppStore store;
  final Desk desk;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: desk.shown,
      builder: (context, index, _) => ListView(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 110),
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            layoutBuilder: (now, before) => Stack(alignment: Alignment.topCenter, children: [...before, ?now]),
            child: store.history.isEmpty
                ? Welcome(store: store)
                : UpNext(key: ValueKey(index), store: store, index: index, page: true),
          ),
        ],
      ),
    );
  }
}

/// Les paiements du mois [index] (année x 12 + mois, janvier = 0) : ceux qui restent s'il est en cours, tous sinon.
class UpNext extends StatelessWidget {
  const UpNext({super.key, required this.store, required this.index, this.page = false});

  final AppStore store;
  final int index;

  /// Seul sur sa page, il commence par la somme de ce qui reste à payer.
  final bool page;

  @override
  Widget build(BuildContext context) {
    final today = store.today;
    List<Occurrence> of(int i) => occurrencesIn(store.history, i ~/ 12, i % 12 + 1);
    final gap = index - (today.year * 12 + today.month - 1);
    final month = monthTitle(index % 12 + 1);
    var rows = of(index);
    if (gap == 0) rows = rows.where((o) => !o.date.isBefore(today)).toList();
    final cents = rows.fold(0, (sum, o) => sum + o.sub.cents);
    // Plus rien ce mois-ci : la suite est le mois prochain.
    if (gap == 0 && rows.isEmpty) rows = of(index + 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (page) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(D.margin, 6, D.margin, 0),
            child: Semantics(
              header: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  gap == 0
                      ? tr('Left to pay in $month', 'Reste à payer en ${monthInSentence(index % 12 + 1)}')
                      : gap > 0
                      ? tr('Expected in $month', 'Prévu en ${monthInSentence(index % 12 + 1)}')
                      : tr('Paid in $month', 'Payé en ${monthInSentence(index % 12 + 1)}'),
                  style: inter(22, medium, D.caption, spacing: -0.6),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(D.margin, 6, D.margin, 10),
            child: LayoutBuilder(
              builder: (context, box) => Align(
                alignment: Alignment.centerLeft,
                child: BigAmount(cents: cents, money: store.money, maxWidth: box.maxWidth),
              ),
            ),
          ),
        ] else ...[
          const SizedBox(height: 18),
          SectionTitle(gap == 0 ? tr('Next up', 'À venir') : month),
          const SizedBox(height: 4),
        ],
        for (final o in rows) SubRow(store: store, sub: o.sub, line: '${dayMonth(o.date)}, ${inDays(o.date, today)}'),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(D.margin, 6, D.margin, 0),
            child: Text(
              tr('No payment this month.', 'Aucun paiement ce mois-là.'),
              style: inter(14.5, regular, D.caption),
            ),
          ),
        if (store.hasExamples) ExamplesNote(onRemove: store.removeExamples),
      ],
    );
  }
}

/// Avant le premier abonnement.
class Welcome extends StatelessWidget {
  const Welcome({super.key, required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(D.margin, 22, D.margin, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Your subscriptions\non one calendar', 'Vos abonnements\nsur un seul calendrier'),
            style: inter(24, bold, D.ink, height: 1.15, spacing: -0.7),
          ),
          const SizedBox(height: 14),
          TextAction(
            tr('Find what you already pay for', 'Trouver ce que vous payez déjà'),
            icon: Icons.manage_search_rounded,
            onTap: () => openFind(context, store),
          ),
          TextAction(
            tr('See an example', 'Voir un exemple'),
            icon: Icons.visibility_outlined,
            onTap: store.addExamples,
          ),
        ],
      ),
    );
  }
}
