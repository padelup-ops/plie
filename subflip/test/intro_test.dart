import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subflip/app.dart';
import 'package:subflip/home.dart';
import 'package:subflip/intro.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/pro.dart';
import 'package:subflip/store.dart';

import 'support.dart';

/// Un téléphone neuf : un stockage vide, l'app telle qu'elle se lance pour la première fois.
Future<AppStore> firstLaunch(
  WidgetTester tester, {
  Locale locale = const Locale('en', 'US'),
  Map<String, Object>? saved,
}) async {
  usePhone(tester);
  SharedPreferences.setMockInitialValues(saved ?? {});
  final prefs = await SharedPreferences.getInstance();
  L.use(locale);
  final store = AppStore(
    catalog: loadCatalog(),
    locale: locale,
    prefs: prefs,
    pro: Pro(owned: true),
    clock: () => DateTime(2026, 12, 17, 9, 41),
  )..load();
  await tester.pumpWidget(SubflipApp(store: store));
  await tester.pump();
  return store;
}

/// Laisse passer du temps image par image, comme sur un téléphone.
Future<void> run(WidgetTester tester, int milliseconds) async {
  for (var t = 0; t < milliseconds; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['INTRO_DIR'];
  if (dir == null) return;
  await expectLater(find.byType(SubflipApp), matchesGoldenFile(Uri.file('$dir/$name.png')));
}

/// Un texte de la présentation (l'écran de l'app, dessous, redit la phrase d'accroche quand il est vide).
Finder inIntro(String text) => find.descendant(of: find.byType(Intro), matching: find.text(text));

void main() {
  setUpAll(loadFonts);

  testWidgets('au premier lancement, la présentation explique l\'app puis laisse la place à l\'écran', (tester) async {
    final store = await firstLaunch(tester);
    expect(find.byType(Intro), findsOneWidget);
    expect(store.introSeen, isFalse);
    expect(inIntro('Your subscriptions\non one calendar'), findsOneWidget);
    final intro = tester.state<IntroState>(find.byType(Intro));

    // Les apps tournent autour du calendrier.
    await run(tester, 900);
    await shot(tester, '1-orbit');

    // Elles se posent sur leur jour : le montant apparaît.
    await tester.tap(find.text('Continue'));
    await run(tester, 400);
    expect(intro.step, 1);
    await run(tester, 250);
    await shot(tester, '2-landing-a');
    await run(tester, 250);
    await shot(tester, '2-landing-b');
    await run(tester, 1500);
    expect(find.text('Each one lands\non its billing day'), findsOneWidget);
    expect(find.text(r'$58.97'), findsNothing); // le montant est dessiné, pas écrit en texte
    await shot(tester, '2-landed');

    // La page tourne.
    await tester.tap(find.text('Continue'));
    await run(tester, 400);
    await run(tester, 330);
    await shot(tester, '3-flip-a');
    await run(tester, 1600);
    expect(intro.step, 2);
    expect(find.text('Due in January'), findsOneWidget);
    await shot(tester, '3-flipped');

    // Le rappel arrive.
    await tester.tap(find.text('Continue'));
    await run(tester, 400);
    await run(tester, 1200);
    expect(find.text('Netflix is due tomorrow'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
    await shot(tester, '4-nudge');

    // Puis l'écran de l'app.
    await tester.tap(find.text('Get started'));
    await run(tester, 200);
    await shot(tester, '5-leaving');
    await run(tester, 600);
    await tester.pump();
    expect(find.byType(Intro), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(store.introSeen, isTrue);
    // L'exemple de la présentation n'a rien laissé dans l'app.
    expect(store.subs, isEmpty);
    await shot(tester, '6-home');

    // Au lancement suivant, elle ne revient pas.
    final prefs = await SharedPreferences.getInstance();
    final again = AppStore(catalog: loadCatalog(), locale: const Locale('en', 'US'), prefs: prefs)..load();
    expect(again.introSeen, isTrue);
  });

  testWidgets('« Passer » mène tout de suite à l\'écran de l\'app', (tester) async {
    final store = await firstLaunch(tester);
    await tester.tap(find.text('Skip'));
    await run(tester, 400);
    await run(tester, 400);
    await tester.pump();
    expect(find.byType(Intro), findsNothing);
    expect(store.introSeen, isTrue);
  });

  testWidgets('en français, et sans mouvement quand le téléphone le demande', (tester) async {
    await firstLaunch(tester, locale: const Locale('fr', 'FR'));
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    expect(inIntro('Vos abonnements\nsur un seul calendrier'), findsOneWidget);
    await shot(tester, 'fr-1');
    for (final title in [
      'Chacun se pose\nsur son jour',
      'Tournez la page :\nvoici ce qui arrive',
      'Un rappel avant\nchaque paiement',
    ]) {
      await tester.tap(find.text('Continuer'));
      await tester.pump();
      await tester.pump();
      expect(find.text(title), findsOneWidget);
    }
    await shot(tester, 'fr-4');
    expect(find.text('Netflix, c’est demain'), findsOneWidget);
    await tester.tap(find.text('C’est parti'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(Intro), findsNothing);
  });

  testWidgets('une app déjà ouverte ne revoit pas la présentation', (tester) async {
    await firstLaunch(tester, saved: {'subflip.intro.v1': true});
    expect(find.byType(Intro), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  // Avec INTRO_FRAMES=/chemin et --update-goldens : la présentation image par image (20 par seconde), pour
  // en faire un film et la regarder bouger.
  testWidgets('film de la présentation', skip: Platform.environment['INTRO_FRAMES'] == null, (tester) async {
    final dir = Platform.environment['INTRO_FRAMES'];
    await firstLaunch(tester);
    var n = 0;
    Future<void> film(int milliseconds) async {
      for (var t = 0; t < milliseconds; t += 50) {
        await tester.pump(const Duration(milliseconds: 50));
        final name = (n++).toString().padLeft(4, '0');
        await expectLater(find.byType(SubflipApp), matchesGoldenFile(Uri.file('$dir/$name.png')));
      }
    }

    await film(2600);
    await tester.tap(find.text('Continue'));
    await film(2600);
    await tester.tap(find.text('Continue'));
    await film(2400);
    await tester.tap(find.text('Continue'));
    await film(2200);
    await tester.tap(find.text('Get started'));
    await film(1600);
  });
}
