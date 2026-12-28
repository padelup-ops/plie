// Les écrans de l'app pour les captures des fiches des stores, en anglais et en français, tels qu'un iPhone
// puis un téléphone Android les montrent. Ne tourne que sur demande :
//   SHOTS_DIR=/chemin flutter test test/store_shots_test.dart --update-goldens
// SHOTS_DEVICE=ipad, duo ou duo-closed : les mêmes écrans sur un iPad de 13 pouces ou un iPhone Duo.
// tools/screens.py les met ensuite en page (titre au-dessus, écran dans un cadre de téléphone).
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subflip/app.dart';
import 'package:subflip/home.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/store.dart';

import 'support.dart';

void main() {
  final dir = Platform.environment['SHOTS_DIR'];
  // Un grand iPhone (430 × 932 points). SHOTS_RATIO : les pixels par point de l'image écrite.
  final ratio = double.tryParse(Platform.environment['SHOTS_RATIO'] ?? '') ?? 3;

  final device = Platform.environment['SHOTS_DEVICE'] ?? '';
  final (size, safe) = switch (device) {
    'ipad' => (const Size(1032, 1376), const EdgeInsets.only(top: 32, bottom: 20)),
    'duo' => duoOpen,
    'duo-closed' => duoClosed,
    _ => (const Size(430, 932), const EdgeInsets.only(top: 59, bottom: 34)),
  };

  for (final locale in const [Locale('en', 'US'), Locale('fr', 'FR')]) {
    for (final platform in [TargetPlatform.iOS, if (device.isEmpty) TargetPlatform.android]) {
      final look = device.isNotEmpty ? device : (platform == TargetPlatform.iOS ? 'ios' : 'android');
      final name = '$look-${locale.languageCode}';

      Future<void> shot(WidgetTester tester, String screen) async {
        await expectLater(find.byType(SubflipApp), matchesGoldenFile(Uri.file('$dir/$name-$screen.png')));
      }

      /// Lance l'app remplie d'abonnements, déroule [play], et la referme.
      void screens(String what, Look look, Future<void> Function(WidgetTester tester, AppStore store) play) {
        testWidgets('fiches ($name) : $what', (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          try {
            usePhone(tester, size: size, pixelRatio: ratio, safe: safe);
            await loadFonts();
            final store = richStore(locale: locale, look: look);
            await tester.pumpWidget(SubflipApp(store: store));
            await run(tester, 400);
            await play(tester, store);
            await tester.pumpWidget(const SizedBox());
            await tester.pump(const Duration(seconds: 8));
          } finally {
            debugDefaultTargetPlatformOverride = null;
          }
          // Du Duo fermé, seul le mois est montré.
        }, skip: dir == null || (device == 'duo-closed' && !what.startsWith('le mois')));
      }

      screens('le mois, ce que tout coûte, la fiche d\'un abonnement', Look.light, (tester, store) async {
        await shot(tester, 'month');
        if (device == 'duo-closed') return;
        await tester.tap(find.bySemanticsLabel(tr('Insights', 'Statistiques')));
        await run(tester, 3400);
        await shot(tester, 'insights');
        await tester.tap(find.bySemanticsLabel(size.width > 700 ? tr('Next', 'À venir') : tr('Month', 'Mois')));
        await run(tester, 500);
        await tester.tap(find.text('Strava').hitTestable().first);
        await run(tester, 2000);
        await shot(tester, 'detail');
      });

      screens('l\'année, en sombre', Look.dark, (tester, store) async {
        tester.state<HomeScreenState>(find.byType(HomeScreen)).month.currentState!.toYear();
        await run(tester, 2000);
        await shot(tester, 'year');
      });

      screens('ajouter un abonnement', Look.light, (tester, store) async {
        await tester.tap(find.bySemanticsLabel(tr('Add a subscription', 'Ajouter un abonnement')).first);
        await run(tester, 1000);
        await shot(tester, 'add');
      });

      screens('ce qu\'on trouve dans un relevé', Look.light, (tester, store) async {
        store.clear();
        await run(tester, 400);
        await tester.tap(find.text(tr('Find what you already pay for', 'Trouver ce que vous payez déjà')));
        await run(tester, 900);
        await tester.enterText(
          find.byType(EditableText).last,
          fr(locale)
              ? '12 oct. NETFLIX.COM 17,99\n12 nov. NETFLIX.COM 17,99\n12 déc. NETFLIX.COM 17,99\n'
                    '8 déc. SPOTIFY P2A4 12,14\n4 déc. CLAUDE.AI 18,00\n2 déc. ICLOUD 2,99\n5 déc. Notion Labs 12,00'
              : 'Oct 12 NETFLIX.COM 17.99\nNov 12 NETFLIX.COM 17.99\nDec 12 NETFLIX.COM 17.99\n'
                    'Dec 8 SPOTIFY P2A4 12.99\nDec 4 CLAUDE.AI 17.00\nDec 2 ICLOUD 2.99\nDec 5 Notion Labs 12.00',
        );
        await run(tester, 200);
        await tester.tap(find.bySemanticsLabel(tr('Look for subscriptions', 'Chercher les abonnements')));
        await run(tester, 3500);
        await tester.tap(find.bySemanticsLabel(RegExp('^(Go through|Passer les)')));
        await run(tester, 1600);
        await shot(tester, 'find');
      });

      screens('les réglages et les rappels', Look.light, (tester, store) async {
        await tester.tap(find.bySemanticsLabel(tr('Settings', 'Réglages')));
        await run(tester, 900);
        await tester.tap(find.bySemanticsLabel(tr('Payment reminders', 'Rappels de paiement')).last);
        await run(tester, 900);
        await tester.tapAt(
          tester.getCenter(find.bySemanticsLabel(tr('Days before', 'Jours avant'))) + const Offset(24, 0),
        );
        await run(tester, 900);
        await shot(tester, 'reminders');
      });
    }
  }
}

bool fr(Locale locale) => locale.languageCode == 'fr';
