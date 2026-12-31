// Le livre : sur iPad et iPhone Duo ouvert, le calendrier à gauche et tout le reste à droite.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subflip/add_page.dart';
import 'package:subflip/app.dart';
import 'package:subflip/book.dart';
import 'package:subflip/detail_page.dart';
import 'package:subflip/home.dart';
import 'package:subflip/intro.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/month_tab.dart';
import 'package:subflip/next_tab.dart';
import 'package:subflip/pro.dart';
import 'package:subflip/store.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);

  Future<AppStore> open(WidgetTester tester, (Size, EdgeInsets) screen, {AppStore? store}) async {
    usePhone(tester, size: screen.$1, safe: screen.$2, pixelRatio: 1);
    final s = store ?? richStore();
    await tester.pumpWidget(SubflipApp(store: s));
    await tester.pumpAndSettle();
    return s;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 8));
  }

  test('le partage de la fenêtre', () {
    BookLayout at((Size, EdgeInsets) s) => BookLayout(s.$1, s.$2);
    // L'iPhone Duo ouvert se coupe exactement sur sa pliure, et la page de droite s'arrête avant la caméra.
    expect(at(duoOpen).left, const Rect.fromLTRB(0, 0, 475.5, 669));
    expect(at(duoOpen).right, const Rect.fromLTRB(475.5, 0, 867, 669));
    expect(at(duoClosed).wide, isFalse);
    expect(at(duoClosed).right, const Rect.fromLTRB(0, 0, 382, 678));
    expect(at((const Size(393, 852), EdgeInsets.zero)).right, const Rect.fromLTRB(0, 0, 393, 852));
    // Trop bas pour un livre (l'iPhone Duo fermé, couché) : une page.
    expect(at((const Size(900, 440), EdgeInsets.zero)).wide, isFalse);
    // Un grand iPad grossit tout, sans dépasser 1,35.
    expect(at((const Size(1376, 1032), EdgeInsets.zero)).scale, 1.35);
    expect(at((const Size(1376, 1032), EdgeInsets.zero)).size.width, closeTo(1376 / 1.35, 0.01));
  });

  for (final (name, screen) in [('iPhone Duo', duoOpen), ('iPad', (const Size(1376, 1032), EdgeInsets.zero))]) {
    testWidgets('$name : toucher le calendrier change la page de droite', (tester) async {
      await open(tester, screen);
      final middle = screen.$1.width / 2;
      expect(tester.getRect(find.byType(MonthTab)).right, closeTo(middle, 0.6));
      expect(tester.getRect(find.byType(NextTab)).left, closeTo(middle, 0.6));

      await tester.tap(dayCell('December 17, 2026'), warnIfMissed: false);
      await run(tester, 900);
      expect(find.byType(DetailPage), findsOneWidget);
      expect(tester.getRect(find.byType(DetailPage)).left, closeTo(middle, 0.6));
      expect(find.byType(MonthTab).hitTestable(), findsOneWidget);

      // Un autre jour : sa fiche prend la place de la première, un seul retour suffit.
      await tester.tap(dayCell('December 20, 2026'), warnIfMissed: false);
      await run(tester, 900);
      expect(find.byType(DetailPage, skipOffstage: false), findsOneWidget);
      expect(find.text('PlayStation Plus'), findsWidgets);
      await tester.tap(find.bySemanticsLabel('Back'));
      await run(tester, 900);
      expect(find.byType(DetailPage), findsNothing);
      expect(find.byType(NextTab).hitTestable(), findsOneWidget);

      // Plusieurs paiements le même jour : le panneau monte sur la page de droite.
      await tester.tap(dayCell('December 23, 2026'), warnIfMissed: false);
      await run(tester, 900);
      expect(tester.getTopLeft(find.text('Duolingo').last).dx, greaterThan(middle));
      await tester.tap(find.text('Duolingo').last);
      await run(tester, 900);
      expect(find.byType(DetailPage), findsOneWidget);
      await close(tester);
    });
  }

  testWidgets('ce qui arrive suit le mois du calendrier', (tester) async {
    await open(tester, duoOpen);
    expect(find.text('Left to pay in December'), findsOneWidget);
    await tester.fling(find.byType(MonthTab), const Offset(-220, 0), 900);
    await run(tester, 1500);
    expect(find.text('Expected in January'), findsOneWidget);
    await close(tester);
  });

  testWidgets('plier et déplier garde la page ouverte, le mois et l\'onglet', (tester) async {
    final store = await open(tester, duoOpen);
    await tester.fling(find.byType(MonthTab), const Offset(-220, 0), 900);
    await run(tester, 1500);
    await tester.tap(find.bySemanticsLabel('All'));
    await run(tester, 600);
    await tester.tap(find.text('Strava').hitTestable().first);
    await run(tester, 900);
    expect(find.byType(DetailPage), findsOneWidget);
    final page = tester.state(find.byType(DetailPage));

    void fold((Size, EdgeInsets) screen) => usePhone(tester, size: screen.$1, safe: screen.$2, pixelRatio: 1);
    fold(duoClosed);
    await run(tester, 600);
    expect(tester.takeException(), isNull);
    expect(tester.state(find.byType(DetailPage)), same(page), reason: 'la fiche reste ouverte, telle quelle');
    expect(tester.getSize(find.byType(DetailPage)), const Size(382, 678));

    fold(duoOpen);
    await run(tester, 600);
    expect(tester.takeException(), isNull);
    expect(tester.state(find.byType(DetailPage)), same(page));
    await tester.tap(find.bySemanticsLabel('Back'));
    await run(tester, 900);
    expect(find.text('Strava').hitTestable(), findsWidgets, reason: 'toujours sur « Tous »');

    fold(duoClosed);
    await run(tester, 600);
    await tester.tap(find.bySemanticsLabel('Month'));
    await run(tester, 600);
    final month = tester.state<HomeScreenState>(find.byType(HomeScreen)).month.currentState!;
    expect(month.index, 2027 * 12, reason: 'le calendrier est resté sur janvier');
    expect(store.subs.length, 12);
    await close(tester);
  });

  testWidgets('ajouter depuis un jour, avec une fiche ouverte', (tester) async {
    await open(tester, duoOpen);
    await tester.tap(dayCell('December 17, 2026'), warnIfMissed: false);
    await run(tester, 900);
    await tester.tap(dayCell('December 18, 2026'), warnIfMissed: false);
    await run(tester, 900);
    expect(find.byType(ServicePage), findsOneWidget);
    expect(find.byType(DetailPage, skipOffstage: false), findsNothing);
    await close(tester);
  });

  testWidgets('les couleurs de l\'heure et de la batterie ne suivent pas la fiche', (tester) async {
    await open(tester, duoOpen);
    await tester.tap(dayCell('December 17, 2026'), warnIfMissed: false);
    await run(tester, 900);
    expect(SystemChrome.latestStyle?.statusBarBrightness, Brightness.light);
    await close(tester);
  });

  for (final (name, screen) in [
    ('duo', duoOpen),
    ('ipad', (const Size(820, 1180), const EdgeInsets.only(top: 24, bottom: 20))),
    ('ferme', duoClosed),
  ]) {
    testWidgets('la présentation ($name)', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = AppStore(
        catalog: loadCatalog(),
        locale: const Locale('en', 'US'),
        prefs: prefs,
        notifier: FakeNotifier(),
        pro: Pro(owned: true),
        clock: () => DateTime(2026, 12, 17, 9, 41),
      )..load();
      L.use(const Locale('en', 'US'));
      usePhone(tester, size: screen.$1, safe: screen.$2, pixelRatio: 1);
      await tester.pumpWidget(SubflipApp(store: store));
      for (var i = 0; i < 5; i++) {
        await run(tester, 2600);
        expect(tester.takeException(), isNull);
        await snap(tester, 'intro_${name}_$i');
        if (i < 4) tester.state<IntroState>(find.byType(Intro)).next();
      }
      tester.state<IntroState>(find.byType(Intro)).next();
      await run(tester, 1500);
      expect(find.byType(Intro), findsNothing);
      expect(find.byType(ServicePage), findsOneWidget);
      await snap(tester, 'intro_${name}_add');
      await close(tester);
    });
  }
}
