import 'package:material_ui/material_ui.dart';

import 'coin.dart';
import 'design.dart';
import 'detail_page.dart';
import 'l10n.dart';
import 'model.dart';
import 'phone.dart';
import 'store.dart';
import 'widgets.dart';

/// Une ligne de liste : la pièce de l'abonnement, son nom, une précision, son prix. Un appui ouvre sa fiche,
/// qui grandit depuis la pièce.
class SubRow extends StatelessWidget {
  const SubRow({super.key, required this.store, required this.sub, required this.line, this.onTap, this.faded = false});

  final AppStore store;
  final Subscription sub;
  final String line;
  final ValueChanged<Rect?>? onTap;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final coin = GlobalKey();
    return Pressable(
      onTap: () {
        final from = rectOf(coin.currentContext!);
        onTap != null ? onTap!(from) : openDetail(context, store, sub, from: from);
      },
      child: Opacity(
        opacity: faded ? 0.5 : 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: D.margin, vertical: 9),
          child: Row(
            children: [
              Coin(CoinLook.of(sub, store.catalog), key: coin, size: 45),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sub.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: inter(16, medium, D.ink, spacing: -0.2),
                    ),
                    const SizedBox(height: 2),
                    Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(13.5, regular, D.caption)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(store.money.brief(sub.cents), style: inter(16, medium, D.ink, spacing: -0.2)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tant que l'app montre l'exemple : ce que sont ces abonnements, et comment s'en défaire.
class ExamplesNote extends StatelessWidget {
  const ExamplesNote({super.key, required this.onRemove});

  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(D.margin, 14, D.margin, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(
              'These are examples. They make way for the first subscription you add.',
              'Ce sont des exemples. Ils laisseront la place au premier abonnement que vous ajouterez.',
            ),
            style: inter(13.5, regular, D.grey, height: 1.35),
          ),
          Pressable(
            onTap: onRemove,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(tr('Remove the examples', 'Retirer les exemples'), style: inter(14.5, semibold, D.ink)),
            ),
          ),
        ],
      ),
    );
  }
}
