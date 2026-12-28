// Chaque écran de l'app sur chaque taille de téléphone, et avec un texte agrandi.
//
// Avec SHOTS_DIR=/chemin et --update-goldens, chaque écran laisse aussi une image dans ce dossier.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subflip/app.dart';
import 'package:subflip/home.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/rows.dart';
import 'package:subflip/store.dart';

import 'support.dart';

Finder _label(Pattern text) => find.bySemanticsLabel(text);

void main() {
  setUpAll(loadFonts);

  // Du plus petit iPhone à l'iPad, et avec un texte agrandi : chaque écran, clair ou sombre, sans débordement.
  for (final (size, scale, fr) in const [
    (Size(320, 568), 1.0, false),
    (Size(375, 667), 1.0, true),
    (Size(393, 852), 1.35, true),
    (Size(430, 932), 1.0, false),
    (Size(820, 1180), 1.0, false),
  ]) {
    testWidgets('rien ne déborde en ${size.width.round()} × ${size.height.round()}, texte × $scale', (tester) async {
      usePhone(tester, size: size, pixelRatio: 1);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final store = richStore(
        locale: fr ? const Locale('fr', 'FR') : const Locale('en', 'US'),
        look: scale > 1 ? Look.dark : Look.light,
      );
      await tester.pumpWidget(SubflipApp(store: store));
      await tester.pumpAndSettle();
      final at = 'size_${size.width.round()}';
      Future<void> seen(String name) async {
        expect(tester.takeException(), isNull, reason: name);
        await snap(tester, '${at}_$name');
      }

      await seen('month');
      tester.state<HomeScreenState>(find.byType(HomeScreen)).month.currentState!.toYear();
      await tester.pumpAndSettle();
      await seen('year');
      await tester.tap(_label(tr('All', 'Tous')));
      await run(tester, 600);
      await seen('all');
      await tester.tap(_label(tr('Insights', 'Statistiques')));
      await run(tester, 3000);
      await seen('insights');
      await tester.tap(_label(tr('All', 'Tous')));
      await run(tester, 600);
      await tester.tap(find.byType(SubRow).hitTestable().first);
      await run(tester, 2000);
      await seen('detail');
      final page = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(
        find.text(tr('Mark as cancelled', 'Marquer comme résilié')),
        160,
        scrollable: page,
      );
      await run(tester, 400);
      await tester.tap(find.text(tr('Mark as cancelled', 'Marquer comme résilié')));
      await run(tester, 1200);
      await seen('cancel');
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.popUntil((r) => r.isFirst);
      await run(tester, 800);
      await tester.tap(_label(tr('Add a subscription', 'Ajouter un abonnement')));
      await run(tester, 900);
      await seen('add');
      await tester.tap(find.text('YouTube Premium').hitTestable().first);
      await run(tester, 1200);
      await seen('price');
      nav.popUntil((r) => r.isFirst);
      await run(tester, 800);
      await tester.tap(_label(tr('Settings', 'Réglages')));
      await run(tester, 900);
      await seen('settings');
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -3000));
      await run(tester, 900);
      await seen('settings_end');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 8));
    });
  }
}
