// Les écrans de l'app pour les captures des fiches des stores, en anglais et en français, tels qu'un iPhone
// puis un téléphone Android les montrent. Ne tourne que sur demande :
//   SHOTS_DIR=/chemin flutter test test/store_shots_test.dart --update-goldens
// tools/screens.py les met ensuite en page (titre au-dessus, écran dans un cadre de téléphone).
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subflip/app.dart';
import 'package:subflip/board.dart';
import 'package:subflip/calendar_pad.dart';
import 'package:subflip/cards.dart';
import 'package:subflip/design.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/model.dart';
import 'package:subflip/pro.dart';

import 'support.dart';

void main() {
  final dir = Platform.environment['SHOTS_DIR'];
  // Un grand iPhone (430 × 932 points). SHOTS_RATIO : les pixels par point de l'image écrite.
  final ratio = double.tryParse(Platform.environment['SHOTS_RATIO'] ?? '') ?? 3;

  for (final locale in const [Locale('en', 'US'), Locale('fr', 'FR')]) {
    for (final platform in const [TargetPlatform.iOS, TargetPlatform.android]) {
      final name = '${platform == TargetPlatform.iOS ? 'ios' : 'android'}-${locale.languageCode}';

      Future<void> shot(WidgetTester tester, String screen) async {
        await expectLater(find.byType(SubflipApp), matchesGoldenFile(Uri.file('$dir/$name-$screen.png')));
      }

      Future<void> phone(WidgetTester tester) async {
        usePhone(tester, size: const Size(430, 932), pixelRatio: ratio);
        await loadFonts();
      }

      testWidgets('fiches ($name) : le mois, la page qui tourne, le mois suivant', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          await phone(tester);
          await tester.pumpWidget(SubflipApp(store: demoStore(locale: locale)));
          await tester.pump();
          await shot(tester, 'month');
          // La flèche « mois suivant » est dessinée dans le calendrier : on la touche là où elle est.
          final pad = tester.getRect(find.byType(CalendarPad));
          final scale = pad.width / D.cardW;
          await tester.tapAt(pad.topLeft + Offset(D.nextX * scale, (D.padTop + D.headerY) * scale));
          await tester.pump();
          // La feuille est levée, la reliure pas encore passée : le mois suivant se découvre dessous.
          await tester.pump(const Duration(milliseconds: 300));
          await shot(tester, 'flip');
          await tester.pumpAndSettle();
          await shot(tester, 'next');
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      }, skip: dir == null);

      testWidgets('fiches ($name) : la planche, le couteau vient de couper', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          await phone(tester);
          final store = demoStore(locale: locale);
          // Une planche bien remplie : l'exemple de l'app, et quatre abonnements de plus.
          final examples = store.subs;
          final more = [
            for (final (service, name, cents, d) in const [
              ('youtube', 'YouTube', 1399, 9),
              ('duolingo', 'Duolingo', 1299, 12),
              ('canva', 'Canva', 1500, 15),
              ('strava', 'Strava', 1199, 23),
            ])
              Subscription(
                id: service,
                name: name,
                serviceId: service,
                cents: cents,
                start: day(2026, 11, d),
                card: const PayCard(CardBrand.visa, '4417'),
              ),
          ];
          // Celui qu'on coupe est au milieu de la planche.
          final cut = more.firstWhere((s) => s.id == 'canva');
          store.seed(
            [...examples.where((s) => s.serviceId != 'netflix'), ...more.where((s) => s != cut)]
              ..insert(5, cut)
              ..add(examples.firstWhere((s) => s.serviceId == 'netflix')),
          );
          await tester.pumpWidget(SubflipApp(store: store));
          await tester.pump();
          Future<void> run(int milliseconds) async {
            for (var t = 0; t < milliseconds; t += 20) {
              await tester.pump(const Duration(milliseconds: 20));
            }
          }

          await tester.tap(find.bySemanticsLabel(tr('Cut subscriptions', 'Couper des abonnements')));
          await run(800);
          final board = tester.state<BoardScreenState>(find.byType(BoardScreen));
          // Un premier abonnement déjà coupé : ce qu'on dépense en moins par an est affiché.
          for (final service in const ['dropbox', 'canva']) {
            final from = board.knifeHandle;
            final to = board.aimAt(store.subs.firstWhere((s) => s.serviceId == service).id);
            final gesture = await tester.startGesture(from);
            for (var i = 1; i <= 10; i++) {
              await gesture.moveTo(Offset.lerp(from, to, i / 10)!);
              await run(40);
            }
            await run(300);
            await gesture.up();
            if (service == 'dropbox') await run(12000);
          }
          // Les deux morceaux s'écartent ; le montant n'a pas encore commencé à descendre.
          await run(220);
          await shot(tester, 'board');
          await run(12000);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      }, skip: dir == null);

      testWidgets('fiches ($name) : ajouter un abonnement', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          await phone(tester);
          await tester.pumpWidget(SubflipApp(store: demoStore(locale: locale)));
          await tester.pump();
          await tester.tap(find.bySemanticsLabel(tr('Add a subscription', 'Ajouter un abonnement')).first);
          await tester.pumpAndSettle();
          await shot(tester, 'add');
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      }, skip: dir == null);

      testWidgets('fiches ($name) : les réglages et les rappels', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          await phone(tester);
          final store = demoStore(locale: locale, notifier: FakeNotifier());
          await tester.pumpWidget(SubflipApp(store: store));
          await tester.pump();
          await tester.tap(find.bySemanticsLabel(tr('Settings', 'Réglages')));
          await tester.pumpAndSettle();
          await tester.tap(find.bySemanticsLabel(tr('Payment reminders', 'Rappels de paiement')).last);
          await tester.pumpAndSettle();
          await shot(tester, 'reminders');
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      }, skip: dir == null);

      testWidgets('fiches ($name) : Subflip Pro', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          await phone(tester);
          final pro = Pro(shop: FakeShop(priceText: locale.languageCode == 'fr' ? '4,99 €' : r'$4.99'));
          await pro.start();
          await tester.pumpWidget(
            SubflipApp(
              store: demoStore(locale: locale, pro: pro),
            ),
          );
          await tester.pump();
          await tester.tap(find.bySemanticsLabel(tr('Add a subscription', 'Ajouter un abonnement')).first);
          await tester.pumpAndSettle();
          await shot(tester, 'pro');
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      }, skip: dir == null);
    }
  }
}
