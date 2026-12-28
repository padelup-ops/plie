import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'l10n.dart';
import 'pro.dart';
import 'store.dart';
import 'widgets.dart';

/// Ouvre la feuille de Subflip Pro : ce qu'il apporte, son prix, le bouton d'achat et la restauration.
Future<void> openPro(BuildContext context, AppStore store) {
  return showSheet<void>(context, (_) => ProSheet(store: store));
}

class ProSheet extends StatefulWidget {
  const ProSheet({super.key, required this.store});

  final AppStore store;

  @override
  State<ProSheet> createState() => _ProSheetState();
}

class _ProSheetState extends State<ProSheet> {
  Pro get pro => widget.store.pro;

  @override
  void initState() {
    super.initState();
    pro.clearNote();
    pro.addListener(_changed);
    // La boutique n'avait peut-être pas répondu à l'ouverture de l'app : on lui redemande le prix.
    pro.refresh();
  }

  @override
  void dispose() {
    pro.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  String? get _note => switch (pro.note) {
    null => null,
    ProNote.pending => tr(
      'Your purchase is waiting for approval. $appName Pro unlocks as soon as it goes through.',
      'Votre achat attend une approbation. $appName Pro se débloquera dès qu’elle sera donnée.',
    ),
    ProNote.failed => tr(
      'The purchase didn’t go through. Try again in a moment.',
      'L’achat n’a pas abouti. Réessayez dans un instant.',
    ),
    ProNote.notFound => tr('No purchase found for this account.', 'Aucun achat trouvé pour ce compte.'),
    ProNote.unavailable => tr(
      'The store can’t be reached right now. Check your connection and try again.',
      'La boutique ne répond pas pour le moment. Vérifiez votre connexion et réessayez.',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final owned = pro.owned;
    final apple = defaultTargetPlatform == TargetPlatform.iOS;
    final price = pro.price;
    final note = _note;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle('$appName Pro'),
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(D.margin, 4, D.margin, MediaQuery.paddingOf(context).bottom + 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  owned
                      ? tr('$appName Pro is unlocked', '$appName Pro est débloqué')
                      : tr('All your subscriptions,\nwithout a limit', 'Tous vos abonnements,\nsans limite'),
                  style: inter(23, medium, D.caption, height: 1.25, spacing: -0.6),
                ),
                const SizedBox(height: 8),
                Text(
                  owned
                      ? tr(
                          'Thank you. Add as many subscriptions as you have.',
                          'Merci. Ajoutez autant d’abonnements que vous en avez.',
                        )
                      : tr(
                          'The free version holds ${Pro.freeLimit} subscriptions. $appName Pro holds them all.',
                          'La version gratuite garde ${Pro.freeLimit} abonnements. $appName Pro les garde tous.',
                        ),
                  style: inter(15.5, regular, D.caption, height: 1.4),
                ),
                const SizedBox(height: 22),
                _Point(tr('Unlimited subscriptions', 'Abonnements illimités')),
                _Point(
                  tr(
                    'Home Screen widgets: what’s left this month and what’s next',
                    'Widgets d’écran d’accueil : le reste du mois et les prochains paiements',
                  ),
                ),
                if (apple)
                  _Point(
                    tr(
                      'Apple Watch complications: the next payment on your watch face',
                      'Complications Apple Watch : le prochain paiement sur votre cadran',
                    ),
                  ),
                _Point(tr('One payment, not a subscription', 'Un seul paiement, pas un abonnement')),
                _Point(
                  apple
                      ? tr(
                          'Yours on every iPhone and iPad signed in to your Apple account',
                          'À vous sur tous les iPhone et iPad de votre compte Apple',
                        )
                      : tr(
                          'Yours on every phone signed in to your Google account',
                          'À vous sur tous les téléphones de votre compte Google',
                        ),
                ),
                const SizedBox(height: 16),
                if (owned) ...[
                  // Les widgets ne s'ajoutent pas depuis l'app : on dit où les trouver.
                  Text(
                    tr(
                      'To add a widget, touch and hold your Home Screen, choose to add a widget, then look for $appName.',
                      'Pour ajouter un widget, touchez longuement l’écran d’accueil, choisissez d’ajouter un widget, puis cherchez $appName.',
                    ),
                    textAlign: TextAlign.center,
                    style: inter(13, regular, D.caption, height: 1.35),
                  ),
                  const SizedBox(height: 18),
                  MainButton(tr('Continue', 'Continuer'), onTap: () => Navigator.of(context).maybePop()),
                ] else ...[
                  MainButton(
                    pro.busy == ProBusy.buying
                        ? tr('One moment…', 'Un instant…')
                        : price == null
                        ? tr('Unlock', 'Débloquer')
                        : tr('Unlock for $price', 'Débloquer pour $price'),
                    enabled: pro.busy == ProBusy.none,
                    onTap: pro.buy,
                  ),
                  if (note != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          note,
                          textAlign: TextAlign.center,
                          style: inter(13, medium, pro.note == ProNote.pending ? D.caption : D.red, height: 1.35),
                        ),
                      ),
                    ),
                  const SizedBox(height: 2),
                  Center(
                    child: Pressable(
                      enabled: pro.busy == ProBusy.none,
                      onTap: pro.restore,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          pro.busy == ProBusy.restoring
                              ? tr('Looking for your purchase…', 'Recherche de votre achat…')
                              : tr('Restore my purchase', 'Restaurer mon achat'),
                          style: inter(14, medium, D.pillText),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Un des apports de Subflip Pro : une coche verte et une ligne de texte.
class _Point extends StatelessWidget {
  const _Point(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: D.green, shape: BoxShape.circle),
            child: Icon(Icons.check_rounded, size: 15, color: D.onGreen),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 1.5),
              child: Text(text, style: inter(15, medium, D.ink, height: 1.3)),
            ),
          ),
        ],
      ),
    );
  }
}
