// La présentation du premier lancement : le tas de pièces, chacune qui s'envole vers son jour, le thème, la devise
// et les rappels, puis les trois façons d'en sortir.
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
    notifier: FakeNotifier(),
    pro: Pro(owned: true),
    clock: () => DateTime(2026, 12, 17, 9, 41),
  )..load();
  await tester.pumpWidget(SubflipApp(store: store));
  await tester.pump();
  return store;
}

Finder _label(Pattern text) => find.bySemanticsLabel(text);

void main() {
  setUpAll(loadFonts);

  testWidgets('du tas de pièces au premier abonnement', (tester) async {
    final store = await firstLaunch(tester);
    final intro = tester.state<IntroState>(find.byType(Intro));
    expect(store.introSeen, isFalse);
    await run(tester, 3000);
    await tester.tap(_label('Get started'));
    await run(tester, 2600);
    expect(intro.step, 1);
    expect(find.text('Payments by day'), findsOneWidget);
    // Toutes les pièces sont arrivées sur leur jour : leur total est là.
    expect(_label(r'$202.00'), findsOneWidget);

    await tester.tap(_label('Choose a theme'));
    await run(tester, 900);
    await tester.tap(find.text('Dark').hitTestable());
    await run(tester, 900);
    expect(store.look, Look.dark);

    await tester.tap(_label('Set your currency'));
    await run(tester, 900);
    expect(find.text('US Dollar'), findsOneWidget);
    await tester.tap(_label('Payment reminders'));
    await run(tester, 600);
    expect(store.remind, isTrue);

    await tester.tap(_label('Almost done'));
    await run(tester, 900);
    expect(find.text('What do you pay for?'), findsOneWidget);
    // Un pas en arrière, puis on revient.
    await tester.tap(_label(RegExp('^Back')));
    await run(tester, 900);
    expect(intro.step, 3);
    intro.next();
    await run(tester, 900);

    await tester.tap(_label('Add your first one'));
    await run(tester, 1500);
    expect(find.byType(Intro), findsNothing);
    expect(find.text('Add your own'), findsOneWidget);
    expect(store.introSeen, isTrue);
    // Les abonnements de la présentation n'ont rien laissé dans l'app.
    expect(store.subs, isEmpty);

    // Au lancement suivant, elle ne revient pas, et les choix sont gardés.
    final prefs = await SharedPreferences.getInstance();
    final again = AppStore(catalog: loadCatalog(), locale: const Locale('en', 'US'), prefs: prefs)..load();
    expect(again.introSeen, isTrue);
    expect(again.look, Look.dark);
    expect(tester.takeException(), isNull);
  });

  testWidgets('« Skip » mène tout de suite à l\'écran de l\'app', (tester) async {
    final store = await firstLaunch(tester);
    await tester.tap(find.text('Skip'));
    await run(tester, 1000);
    expect(find.byType(Intro), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Your subscriptions\non one calendar'), findsOneWidget);
    expect(store.introSeen, isTrue);
  });

  testWidgets('la dernière page mène aussi à la recherche dans un relevé', (tester) async {
    await firstLaunch(tester);
    final intro = tester.state<IntroState>(find.byType(Intro));
    for (var i = 0; i < 4; i++) {
      intro.next();
      await run(tester, 700);
    }
    await tester.tap(find.text('Find them in a bank statement'));
    await run(tester, 1500);
    expect(find.byType(Intro), findsNothing);
    expect(find.text('Find what you already pay for'), findsWidgets);
    expect(find.byType(EditableText), findsOneWidget);
  });

  testWidgets('en français, et sans mouvement quand le téléphone le demande', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await firstLaunch(tester, locale: const Locale('fr', 'FR'));
    for (final (button, title) in [
      ('Commencer', 'Un jour, un paiement'),
      ('Choisir un thème', 'Thème'),
      ('Choisir la devise', 'Devise'),
      ('Presque fini', 'Que payez-vous ?'),
    ]) {
      await tester.tap(_label(button));
      await tester.pump();
      await tester.pump();
      expect(find.text(title), findsOneWidget, reason: title);
    }
    await tester.tap(find.text('Regarder d’abord'));
    await run(tester, 400);
    expect(find.byType(Intro), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('une app déjà ouverte ne revoit pas la présentation', (tester) async {
    await firstLaunch(tester, saved: {'subflip.intro.v1': true});
    expect(find.byType(Intro), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
  });
}
