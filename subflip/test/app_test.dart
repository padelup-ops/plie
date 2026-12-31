// L'app de bout en bout, sur un écran de téléphone simulé : le mois et ses fils, l'année, les listes, les
// statistiques, la fiche d'un abonnement, l'ajout, la recherche dans un relevé, les réglages, le français.
//
// Avec SHOTS_DIR=/chemin et --update-goldens, chaque étape laisse aussi une image dans ce dossier.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subflip/app.dart';
import 'package:subflip/design.dart';
import 'package:subflip/home.dart';
import 'package:subflip/model.dart';
import 'package:subflip/rows.dart';
import 'package:subflip/store.dart';

import 'support.dart';

Finder _label(Pattern text) => find.bySemanticsLabel(text);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Tape un prix sur le clavier de l'app.
Future<void> _type(WidgetTester tester, String keys) async {
  for (final key in keys.split('')) {
    await tester.tap(find.text(key).last);
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pumpAndSettle();
}

/// Les noms des lignes à l'écran, de haut en bas.
List<String> _rows(WidgetTester tester) =>
    tester.widgetList<SubRow>(find.byType(SubRow).hitTestable()).map((r) => r.sub.name).toList();

Future<AppStore> _rich(WidgetTester tester, {Locale locale = const Locale('en', 'US'), Look look = Look.light}) async {
  usePhone(tester);
  final store = richStore(locale: locale, look: look);
  await tester.pumpWidget(SubflipApp(store: store));
  await tester.pumpAndSettle();
  return store;
}

void main() {
  setUpAll(loadFonts);

  testWidgets('le mois : son total, ce qui est payé, ce qui reste, et les prochains paiements', (tester) async {
    await start(tester);
    expect(_label('December 2026'), findsOneWidget);
    expect(_label(r'$73.96'), findsOneWidget);
    // Notion (le 2) et Google One (le 6) sont déjà payés le 17.
    expect(find.text(r'$14.99 paid, $58.97 to go'), findsOneWidget);
    expect(find.text('Next up'), findsOneWidget);
    expect(find.text('Dec 18, tomorrow'), findsOneWidget);
    expect(tester.widgetList<SubRow>(find.byType(SubRow)).first.sub.name, 'Spotify');
    // VoiceOver lit chaque jour, avec ce qui s'y paie.
    expect(_label('December 18, 2026, Spotify'), findsOneWidget);
    expect(_label('December 22, 2026'), findsOneWidget);
  });

  testWidgets('balayer passe au mois suivant ; « Today » ramène au mois en cours', (tester) async {
    await start(tester);
    Future<void> swipe(double dx) async {
      await tester.flingFrom(const Offset(196, 420), Offset(dx, 0), 900);
      await tester.pumpAndSettle();
    }

    await swipe(-160);
    expect(_label('January 2027'), findsOneWidget);
    expect(find.text('Expected in 6 payments'), findsOneWidget);
    await swipe(160);
    expect(_label('December 2026'), findsOneWidget);
    expect(find.text('Today'), findsNothing);
    await swipe(160);
    expect(_label('November 2026'), findsOneWidget);
    expect(find.text('Paid in 6 payments'), findsOneWidget);
    await swipe(160);
    expect(find.text('No payment this month.'), findsOneWidget);
    await _tap(tester, find.text('Today'));
    expect(_label('December 2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pincer montre l\'année, toucher un mois l\'ouvre', (tester) async {
    await _rich(tester);
    final a = await tester.startGesture(const Offset(110, 400));
    final b = await tester.startGesture(const Offset(280, 560));
    for (var i = 0; i < 10; i++) {
      await a.moveBy(const Offset(6, 5));
      await b.moveBy(const Offset(-6, -5));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(_label('2026'), findsOneWidget);
    expect(find.textContaining('payments, about'), findsOneWidget);
    // Balayer change d'année, et le titre ramène au mois.
    await tester.flingFrom(const Offset(196, 420), const Offset(160, 0), 900);
    await tester.pumpAndSettle();
    expect(_label('2025'), findsOneWidget);
    await _tap(tester, find.text('Today'));
    expect(_label('2026'), findsOneWidget);
    await tester.tapAt(const Offset(200, 330));
    await tester.pumpAndSettle();
    expect(_label(RegExp(r'^[A-Z][a-z]+ 2026$')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('toucher un jour : vide il propose l\'ajout, occupé il ouvre la fiche, à deux il laisse choisir', (
    tester,
  ) async {
    await _rich(tester);
    Future<void> touch(String date) async {
      await tester.tapAt(tester.getCenter(dayCell(date)));
      await tester.pumpAndSettle();
    }

    await touch('December 22, 2026');
    expect(find.text('Add your own'), findsOneWidget);
    await _tap(tester, _label('Back'));
    await touch('December 17, 2026');
    expect(find.text('Paid so far'), findsOneWidget);
    await _tap(tester, _label('Back'));
    // Figma et Duolingo tombent tous les deux le 23.
    await touch('December 23, 2026');
    expect(find.text('Paid so far'), findsNothing);
    await _tap(tester, find.text('Duolingo').hitTestable().last);
    expect(find.text('Paid so far'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ajouter depuis le catalogue : la recherche, le prix au clavier, la pièce tombe sur son jour', (
    tester,
  ) async {
    final store = await start(tester, empty: true);
    expect(find.text('Your subscriptions\non one calendar'), findsOneWidget);
    await _tap(tester, _label('Add a subscription').first);
    expect(find.text('Popular'), findsOneWidget);
    await tester.enterText(find.byType(EditableText).first, 'netf');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Netflix').hitTestable().first);
    // Sans prix, le bouton n'ajoute rien.
    await _tap(tester, _label('Add Netflix'));
    expect(store.subs, isEmpty);
    await _type(tester, '17.99');
    // Pas de troisième chiffre après la virgule ; l'effacement enlève le dernier.
    await _type(tester, '5');
    await _tap(tester, _label('Delete a digit'));
    await _type(tester, '8');
    await tester.tap(_label('Add Netflix'));
    await run(tester, 2000);
    expect(store.subs.single.cents, 1798);
    expect(store.subs.single.start, store.today);
    expect(find.text('Your subscriptions\non one calendar'), findsNothing);
    expect(_label('December 17, 2026, Netflix'), findsOneWidget);
    expect(_label(r'$17.98'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la phrase de l\'ajout : tous les ans, un autre jour, un essai, une note, une carte', (tester) async {
    final store = await start(tester, empty: true);
    await _tap(tester, _label('Add a subscription').first);
    await _tap(tester, find.text('Add your own'));
    await tester.enterText(find.byType(EditableText).last, 'Gym');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await _type(tester, '240');
    await _tap(tester, find.text('every month'));
    await _tap(tester, find.text('Yearly'));
    await _tap(tester, find.text('Dec 17, 2026'));
    await _tap(tester, _label('December 29, 2026').last);
    await _tap(tester, find.text('Free trial first'));
    await _tap(tester, find.text('14 days'));
    await _tap(tester, find.text('Add a note'));
    await tester.enterText(find.byType(EditableText).last, 'With Sam');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    if (find.text('Save').hitTestable().evaluate().isNotEmpty) await _tap(tester, find.text('Save').last);
    await tester.tap(_label('Add Gym'));
    await run(tester, 2000);
    final sub = store.subs.single;
    expect((sub.name, sub.cents, sub.unit, sub.trialDays, sub.note), ('Gym', 24000, CycleUnit.year, 14, 'With Sam'));
    expect(sub.serviceId, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la fiche : modifier le prix, puis résilier et remettre en cours', (tester) async {
    final store = await _rich(tester);
    await _tap(tester, find.text('Strava').hitTestable().first);
    expect(find.text('15 payments since Sep 17, 2025'), findsOneWidget);
    await _tap(tester, _label('Edit'));
    await _tap(tester, _label('Delete a digit'));
    await _type(tester, '5');
    await _tap(tester, _label('Save'));
    expect(store.subs.firstWhere((s) => s.id == 'strava').cents, 1195);

    final page = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(find.text('Mark as cancelled'), 200, scrollable: page);
    await tester.ensureVisible(find.text('Mark as cancelled'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Mark as cancelled'));
    expect(find.text('Did you cancel Strava?'), findsOneWidget);
    expect(store.cuts, isEmpty);
    await tester.tap(_label('Mark as cancelled').last);
    await run(tester, 5000);
    expect(store.cuts.single.id, 'strava');
    expect(store.cuts.single.ended, day(2026, 12, 17));
    expect(store.savedPerYear, 1195 * 12);
    await tester.pumpAndSettle();
    if (find.text('Mark as active again').evaluate().isEmpty) {
      await tester.scrollUntilVisible(find.text('Mark as active again'), 200, scrollable: page);
    }
    await _tap(tester, find.text('Mark as active again'));
    await run(tester, 2000);
    expect(store.cuts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('supprimer demande confirmation, puis revient au mois', (tester) async {
    final store = await start(tester);
    await _tap(tester, find.text('Spotify').hitTestable().first);
    await _tap(tester, _label('Delete'));
    expect(find.text('Delete Spotify?'), findsOneWidget);
    expect(store.subs, hasLength(6));
    await _tap(tester, find.text('Delete for good'));
    expect(store.subs, hasLength(5));
    expect(find.text('Paid so far'), findsNothing);
    expect(find.text('Spotify'), findsNothing);
    // Le dernier parti, l'app redevient celle du premier jour.
    store.clear();
    await tester.pumpAndSettle();
    expect(find.text('Your subscriptions\non one calendar'), findsOneWidget);
  });

  testWidgets('« All » : le total par mois et le tri', (tester) async {
    final store = await _rich(tester);
    await _tap(tester, find.text('All'));
    expect(find.text('All 12 subscriptions'), findsOneWidget);
    expect(_rows(tester).first, 'Strava');
    await _tap(tester, find.text('Price'));
    expect(store.sort, SortMode.price);
    expect(_rows(tester).first, 'Adobe Creative Cloud');
    await _tap(tester, find.text('Name'));
    expect(_rows(tester).take(2), ['Adobe Creative Cloud', 'Amazon Prime']);
    store.cut('adobe');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(SubRow).hitTestable().first, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Since Dec 14, 2026'), findsOneWidget);
  });

  testWidgets('« Insights » : le coût par an, par mois, par jour, et où ça part', (tester) async {
    await _rich(tester);
    await tester.tap(find.text('Insights'));
    await run(tester, 3000);
    expect(find.text('12 subscriptions cost you'), findsOneWidget);
    expect(_label(r'$2,082.04'), findsOneWidget);
    await tester.tap(find.text('year'));
    await run(tester, 800);
    expect(find.text('month'), findsOneWidget);
    expect(_label(r'$173.50'), findsOneWidget);
    await tester.dragFrom(const Offset(200, 690), const Offset(0, -500));
    await run(tester, 600);
    expect(find.text('Where it goes'), findsOneWidget);
    expect(find.text('Design'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('les réglages : le thème, la semaine, la sauvegarde', (tester) async {
    final store = await _rich(tester);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      if (call.method == 'Clipboard.getData') return {'text': copied};
      return null;
    });
    await _tap(tester, _label('Settings'));
    final light = D.paper;
    await _tap(tester, find.text('Dark'));
    expect(store.look, Look.dark);
    expect(D.paper, isNot(light));
    Future<void> reach(Finder finder) async {
      await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
    }

    await reach(find.text('Sunday'));
    await _tap(tester, find.text('Sunday'));
    expect(store.weekStart, DateTime.sunday);
    await reach(find.text('export a copy'));
    await tester.tap(find.text('export a copy'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(AppStore.backupSize(copied!), 12);
    await tester.pump(const Duration(seconds: 7));
    await reach(find.text('delete everything'));
    await _tap(tester, find.text('delete everything'));
    expect(store.subs, hasLength(12));
    await _tap(tester, find.text('Delete everything'));
    expect(store.subs, isEmpty);
    await tester.tap(find.text('import a backup'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(store.subs, hasLength(12));
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('chercher dans un relevé collé : chaque trouvaille se garde ou se laisse', (tester) async {
    final store = await start(tester, empty: true);
    await _tap(tester, find.text('Find what you already pay for'));
    await tester.enterText(
      find.byType(EditableText).last,
      'Dec 12 NETFLIX.COM 17.99\nDec 8 SPOTIFY P2A4 12.99\nDec 3 OPENAI *CHATGPT SUBSCR 20.00\nDec 2 GROCERY 45.10',
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(_label('Look for subscriptions'));
    await run(tester, 3500);
    expect(find.text('Found 3 subscriptions'), findsOneWidget);
    // Rien n'entre sans l'accord de la personne.
    expect(store.subs, isEmpty);
    await tester.tap(_label(RegExp('^Go through')));
    await run(tester, 1500);
    await tester.tap(_label('Skip'));
    await run(tester, 1200);
    await tester.tap(_label('Add'));
    await run(tester, 1200);
    await tester.tap(_label('Add'));
    await run(tester, 2500);
    expect(find.text('You added 2 subscriptions'), findsOneWidget);
    await tester.tap(_label('See the calendar'));
    await run(tester, 2500);
    expect(store.subs.map((s) => s.serviceId), ['netflix', 'spotify']);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(_label('December 12, 2026, Netflix'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('en français', (tester) async {
    await _rich(tester, locale: const Locale('fr', 'FR'));
    expect(_label('Décembre 2026'), findsOneWidget);
    expect(find.text('À venir'), findsOneWidget);
    expect(find.textContaining('payés'), findsOneWidget);
    await _tap(tester, find.text('Tous'));
    expect(find.text('Vos 12 abonnements'), findsOneWidget);
    await _tap(tester, _label('Réglages'));
    expect(find.text('Thème'), findsOneWidget);
  });
}
