import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subflip/app.dart';
import 'package:subflip/board.dart';
import 'package:subflip/cards.dart';
import 'package:subflip/edit_sheet.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/model.dart';
import 'package:subflip/pro.dart';
import 'package:subflip/reminders.dart';
import 'package:subflip/rolling_amount.dart';
import 'package:subflip/store.dart';

import 'support.dart';

final _now = DateTime(2026, 12, 17, 9, 41);
const _visa = PayCard(CardBrand.visa, '4417');
const _master = PayCard(CardBrand.mastercard, '4962');

Subscription _sub(
  String service,
  String name,
  int cents,
  int d,
  PayCard? card, {
  CycleUnit unit = CycleUnit.month,
  int m = 11,
}) {
  return Subscription(
    id: service,
    name: name,
    serviceId: service,
    cents: cents,
    start: day(2026, m, d),
    unit: unit,
    card: card,
  );
}

/// Quatre abonnements mensuels sur deux cartes, deux annuels.
List<Subscription> _list() => [
  _sub('netflix', 'Netflix', 1999, 4, _visa),
  _sub('icloud', 'iCloud+', 299, 19, _visa),
  _sub('youtube', 'YouTube Premium', 1599, 29, _master),
  _sub('spotify', 'Spotify', 1299, 18, _visa),
  _sub('notion', 'Notion', 9600, 5, _visa, unit: CycleUnit.year, m: 1),
  _sub('dropbox', 'Dropbox', 11988, 9, _master, unit: CycleUnit.year, m: 9),
];

Future<AppStore> _open(
  WidgetTester tester, {
  Locale locale = const Locale('en', 'US'),
  List<Subscription>? subs,
  bool pro = true,
  bool still = false,
}) async {
  usePhone(tester);
  if (still) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  SharedPreferences.setMockInitialValues({'subflip.intro.v1': true});
  L.use(locale);
  final store = AppStore(
    catalog: loadCatalog(),
    locale: locale,
    prefs: await SharedPreferences.getInstance(),
    pro: Pro(owned: pro),
    clock: () => _now,
  )..load();
  store.seed(subs ?? _list());
  await tester.pumpWidget(SubflipApp(store: store));
  await tester.pump();
  await tester.tap(find.bySemanticsLabel(tr('Cut subscriptions', 'Couper des abonnements')));
  await _run(tester, 600);
  expect(find.byType(BoardScreen), findsOneWidget);
  return store;
}

Future<void> _run(WidgetTester tester, int milliseconds) async {
  for (var t = 0; t < milliseconds; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['BOARD_DIR'];
  if (dir == null) return;
  await expectLater(find.byType(SubflipApp), matchesGoldenFile(Uri.file('$dir/$name.png')));
}

BoardScreenState _board(WidgetTester tester) => tester.state<BoardScreenState>(find.byType(BoardScreen));

String _amount(WidgetTester tester) => tester
    .widget<RollingAmount>(find.descendant(of: find.byType(BoardScreen), matching: find.byType(RollingAmount)))
    .text;

/// Prend le couteau par le manche et l'amène sur un abonnement, sans le lâcher.
Future<TestGesture> _bring(WidgetTester tester, String id, {Future<void> Function(int ms)? film}) async {
  final step = film ?? (ms) => _run(tester, ms);
  final board = _board(tester);
  final from = board.knifeHandle, to = board.aimAt(id);
  final gesture = await tester.startGesture(from);
  for (var i = 1; i <= 8; i++) {
    await gesture.moveTo(Offset.lerp(from, to, Curves.easeInOut.transform(i / 8))!);
    await step(50);
  }
  await step(400);
  return gesture;
}

void main() {
  setUpAll(loadFonts);

  testWidgets('lâcher le couteau sur un abonnement le coupe ; on peut annuler', (tester) async {
    final store = await _open(tester);
    expect(_amount(tester), r'$51.96');
    await _shot(tester, '1-board');

    final gesture = await _bring(tester, 'netflix');
    await _shot(tester, '2-aim');
    expect(store.subs, hasLength(6), reason: 'tenir le couteau au-dessus ne coupe rien');
    await gesture.up();
    await _run(tester, 200);
    await _shot(tester, '3-slice');
    await _run(tester, 150);
    await _shot(tester, '4-fall');
    await _run(tester, 1500);
    expect(store.subs.map((s) => s.id), isNot(contains('netflix')));
    expect(store.cuts.single.id, 'netflix');
    expect(_amount(tester), r'$31.97');
    expect(find.textContaining('Remember to cancel it with them too'), findsOneWidget);
    expect(find.textContaining('\$239.88\u00A0less\u00A0a\u00A0year', findRichText: true), findsOneWidget);
    await _shot(tester, '5-after');

    await tester.tap(find.text('Undo'));
    await _run(tester, 800);
    expect(store.subs.first.id, 'netflix', reason: 'il retrouve sa place');
    expect(store.cuts, isEmpty);
    expect(_amount(tester), r'$51.96');
    await _run(tester, 10000);
  });

  testWidgets('lâcher le couteau à côté ne coupe rien', (tester) async {
    final store = await _open(tester);
    final board = _board(tester);
    final gesture = await tester.startGesture(board.knifeHandle);
    await gesture.moveBy(const Offset(4, 30));
    await _run(tester, 400);
    await gesture.up();
    await _run(tester, 1000);
    expect(store.cuts, isEmpty);
    // Un geste interrompu par le téléphone non plus, même au-dessus d'un abonnement.
    final other = await _bring(tester, 'spotify');
    await other.cancel();
    await _run(tester, 1000);
    expect(store.cuts, isEmpty);
  });

  testWidgets('annuel, et le choix de la carte avec ses totaux', (tester) async {
    await _open(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^Card\\b')));
    await _run(tester, 300);
    expect(find.text('Visa 4417'), findsOneWidget);
    expect(find.text('Mastercard 4962'), findsOneWidget);
    expect(find.text(r'$35.97'), findsOneWidget);
    await _shot(tester, '6-cards');
    await tester.tap(find.text('Mastercard 4962'));
    await _run(tester, 900);
    expect(_amount(tester), r'$15.99');
    await _shot(tester, '7-one-card');

    await tester.tap(find.text('Annual'));
    await _run(tester, 900);
    expect(_amount(tester), r'$119.88');
    expect(find.text('a year'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('^Card\\b')));
    await _run(tester, 300);
    await tester.tap(find.text('All cards'));
    await _run(tester, 900);
    expect(_amount(tester), r'$215.88');
    await _shot(tester, '8-annual');
  });

  testWidgets('toucher un autocollant l\'ouvre ; en français, beaucoup d\'abonnements défilent', (tester) async {
    final all = loadCatalog().all.take(17).toList();
    await _open(
      tester,
      locale: const Locale('fr', 'FR'),
      subs: [for (final (i, s) in all.indexed) _sub(s.id, s.name, 999 + i * 100, 1 + i, i.isEven ? _visa : null)],
    );
    expect(find.text('Abonnements de décembre'), findsOneWidget);
    await _shot(tester, '9-many-fr');
    await tester.drag(find.byKey(ValueKey('sticker-${all[7].id}')), const Offset(0, -900));
    await _run(tester, 900);
    await _shot(tester, '10-many-scrolled');
    final last = all[16];
    final gesture = await _bring(tester, last.id);
    await gesture.up();
    await _run(tester, 1700);
    expect(_board(tester).store.cuts.single.id, last.id);
    await tester.tap(find.byKey(ValueKey('sticker-${all[13].id}')));
    await _run(tester, 600);
    expect(find.byType(EditorSheet), findsOneWidget);
    await _run(tester, 10000);
  });

  testWidgets('sans animations, couper est immédiat ; la liste des coupés remet un abonnement', (tester) async {
    final store = await _open(tester, still: true);
    _board(tester).cut('spotify');
    await tester.pump();
    expect(store.cuts.single.id, 'spotify');
    await _run(tester, 400);
    await tester.tap(find.textContaining('less\u00A0a\u00A0year', findRichText: true));
    await _run(tester, 600);
    expect(find.byType(CutsSheet), findsOneWidget);
    await _shot(tester, '11-cuts');
    await tester.tap(find.text('Bring back'));
    await _run(tester, 300);
    expect(store.cuts, isEmpty);
    expect(store.subs, hasLength(6));
    await _run(tester, 10000);
  });

  testWidgets('version gratuite pleine : remettre un abonnement propose Subflip Pro', (tester) async {
    final store = await _open(tester, pro: false, still: true);
    _board(tester).cut('spotify');
    await _run(tester, 400);
    expect(store.canAdd, isFalse);
    await tester.tap(find.textContaining('less\u00A0a\u00A0year', findRichText: true));
    await _run(tester, 600);
    await tester.tap(find.text('Bring back'));
    await _run(tester, 600);
    expect(find.text('All your subscriptions,\nwithout a limit'), findsOneWidget);
    expect(store.cuts, hasLength(1));
    await _run(tester, 10000);
  });

  testWidgets('noter une nouvelle carte dans la fiche', (tester) async {
    final store = await _open(tester);
    await tester.tap(find.byKey(const ValueKey('sticker-spotify')));
    await _run(tester, 600);
    await tester.ensureVisible(find.text('New card'));
    await _run(tester, 300);
    await tester.tap(find.text('New card'));
    await _run(tester, 300);
    await tester.tap(find.bySemanticsLabel('Amex'));
    await tester.enterText(find.byKey(const ValueKey('last4')), '10054321');
    await _run(tester, 300);
    await tester.ensureVisible(find.byKey(const ValueKey('last4')));
    await _run(tester, 300);
    await _shot(tester, '12-new-card');
    await tester.tap(find.text('Save'));
    await _run(tester, 600);
    expect(store.subs.firstWhere((s) => s.id == 'spotify').card, const PayCard(CardBrand.amex, '1005'));
  });

  test('un abonnement coupé garde son passé, et ne compte plus ensuite', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    L.use(const Locale('en', 'US'));
    AppStore make() =>
        AppStore(catalog: loadCatalog(), locale: const Locale('en', 'US'), prefs: prefs, clock: () => _now)..load();
    final store = make()..seed(_list());
    store.cut('netflix'); // payé les 4 novembre et 4 décembre
    store.cut('spotify'); // attendu le 18 décembre, demain
    expect(occurrencesIn(store.history, 2026, 12).map((o) => o.sub.id), containsAll(['netflix', 'icloud']));
    expect(occurrencesIn(store.history, 2026, 12).map((o) => o.sub.id), isNot(contains('spotify')));
    expect(occurrencesIn(store.history, 2027, 1).map((o) => o.sub.id), isNot(contains('netflix')));
    expect(store.savedPerYear, (1999 + 1299) * 12);
    final reminders = planReminders(subs: store.subs, now: _now, daysBefore: 1, minuteOfDay: 540, money: store.money);
    expect(jsonEncode([for (final r in reminders) '${r.title} ${r.body}']), isNot(contains('Spotify')));

    // Tout est retrouvé à la réouverture : les coupés, leur date, les cartes.
    final again = make();
    expect(again.cuts.map((s) => s.id), ['netflix', 'spotify']);
    expect(again.cuts.first.ended, day(2026, 12, 17));
    expect(again.subs.first.card, _visa);
    again.remove('netflix');
    again.restore('spotify', at: 0);
    expect(again.cuts, isEmpty);
    expect(again.subs.first.id, 'spotify');
    expect(again.subs.first.ended, isNull);
  });

  test('les cartes : lecture, écriture, valeurs abîmées', () {
    expect(PayCard.fromJson(_visa.toJson()), _visa);
    expect(PayCard.fromJson('paypal:'), const PayCard(CardBrand.paypal));
    for (final bad in [null, 3, 'visa', 'visa:12', 'visa:12345', 'carte:1234']) {
      expect(PayCard.fromJson(bad), isNull, reason: '$bad');
    }
  });

  // Avec BOARD_FRAMES=/chemin et --update-goldens : la planche image par image (20 par seconde).
  testWidgets('film de la planche', skip: Platform.environment['BOARD_FRAMES'] == null, (tester) async {
    final dir = Platform.environment['BOARD_FRAMES'];
    await _open(tester);
    var n = 0;
    Future<void> film(int milliseconds) async {
      for (var t = 0; t < milliseconds; t += 50) {
        await tester.pump(const Duration(milliseconds: 50));
        final name = (n++).toString().padLeft(4, '0');
        await expectLater(find.byType(SubflipApp), matchesGoldenFile(Uri.file('$dir/$name.png')));
      }
    }

    await film(700);
    for (final id in ['youtube', 'netflix']) {
      final gesture = await _bring(tester, id, film: film);
      await gesture.up();
      await film(1900);
    }
    await tester.tap(find.text('Annual'));
    await film(1000);
    final gesture = await _bring(tester, 'dropbox', film: film);
    await gesture.up();
    await film(2200);
  });
}
